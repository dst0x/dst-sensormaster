package id.dani.sensor_modbus

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/**
 * USB host serial untuk adapter USB-to-RS485: CH340 (1A86), CP210x (10C4),
 * FTDI (0403). Bulk transfer langsung tanpa library eksternal.
 */
class MainActivity : FlutterActivity() {
    private var connection: UsbDeviceConnection? = null
    private var iface: UsbInterface? = null
    private var epIn: UsbEndpoint? = null
    private var epOut: UsbEndpoint? = null
    private var device: UsbDevice? = null

    private val usbManager get() = getSystemService(Context.USB_SERVICE) as UsbManager

    private fun serialDevices(): List<UsbDevice> =
        usbManager.deviceList.values.filter {
            it.vendorId in intArrayOf(0x1A86, 0x10C4, 0x0403, 0x067B)
        }

    private fun label(d: UsbDevice): String {
        val chip = when (d.vendorId) {
            0x1A86 -> "CH340"
            0x10C4 -> "CP210x"
            0x0403 -> "FTDI"
            0x067B -> "PL2303"
            else -> "USB serial"
        }
        return "$chip ${d.deviceName} (${"%04X".format(d.vendorId)}:${"%04X".format(d.productId)})"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sensor_modbus/usb")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "list" -> result.success(serialDevices().map { label(it) })
                    "open" -> {
                        val port = call.argument<String>("port") ?: ""
                        val baud = call.argument<Int>("baud") ?: 9600
                        val parity = call.argument<String>("parity") ?: "N"
                        val stopBits = call.argument<Int>("stopBits") ?: 1
                        thread {
                            try {
                                openDevice(port, baud, parity, stopBits)
                                runOnUiThread { result.success(null) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("USB", e.message, null) }
                            }
                        }
                    }
                    "close" -> {
                        closeDevice()
                        result.success(null)
                    }
                    "transact" -> {
                        val frame = call.argument<ByteArray>("frame") ?: ByteArray(0)
                        val timeout = call.argument<Int>("timeoutMs") ?: 800
                        thread {
                            try {
                                val resp = transact(frame, timeout)
                                runOnUiThread { result.success(resp) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("USB", e.message, null) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requestPermission(d: UsbDevice) {
        if (usbManager.hasPermission(d)) return
        val action = "id.dani.sensor_modbus.USB_PERMISSION"
        val latch = java.util.concurrent.CountDownLatch(1)
        var granted = false
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                latch.countDown()
            }
        }
        val flags = if (Build.VERSION.SDK_INT >= 33) Context.RECEIVER_NOT_EXPORTED else 0
        registerReceiver(receiver, IntentFilter(action), flags)
        val pi = PendingIntent.getBroadcast(
            this, 0, Intent(action).setPackage(packageName),
            PendingIntent.FLAG_MUTABLE,
        )
        usbManager.requestPermission(d, pi)
        latch.await(30, java.util.concurrent.TimeUnit.SECONDS)
        unregisterReceiver(receiver)
        if (!granted) throw Exception("Izin USB ditolak. Izinkan akses perangkat USB saat diminta Android.")
    }

    private fun openDevice(port: String, baud: Int, parity: String, stopBits: Int) {
        closeDevice()
        val d = serialDevices().firstOrNull { label(it) == port }
            ?: serialDevices().firstOrNull()
            ?: throw Exception("Adapter USB-to-RS485 tidak ditemukan. Colokkan adapter lewat kabel OTG.")
        requestPermission(d)
        val conn = usbManager.openDevice(d)
            ?: throw Exception("Tidak bisa membuka perangkat USB.")
        // Cari interface dengan endpoint bulk IN+OUT.
        var foundIface: UsbInterface? = null
        var foundIn: UsbEndpoint? = null
        var foundOut: UsbEndpoint? = null
        for (i in 0 until d.interfaceCount) {
            val itf = d.getInterface(i)
            var ein: UsbEndpoint? = null
            var eout: UsbEndpoint? = null
            for (e in 0 until itf.endpointCount) {
                val ep = itf.getEndpoint(e)
                if (ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                    if (ep.direction == UsbConstants.USB_DIR_IN) ein = ep else eout = ep
                }
            }
            if (ein != null && eout != null) {
                foundIface = itf; foundIn = ein; foundOut = eout; break
            }
        }
        val itf = foundIface ?: throw Exception("Endpoint bulk serial tidak ditemukan pada adapter.")
        if (!conn.claimInterface(itf, true)) throw Exception("Gagal claim interface USB.")
        device = d; connection = conn; iface = itf; epIn = foundIn; epOut = foundOut
        configureChip(d, conn, baud, parity, stopBits)
    }

    private fun configureChip(d: UsbDevice, conn: UsbDeviceConnection, baud: Int, parity: String, stopBits: Int) {
        val parityBits = when (parity) { "E" -> 2; "O" -> 1; else -> 0 }
        when (d.vendorId) {
            0x10C4 -> { // CP210x
                conn.controlTransfer(0x41, 0x00, 0x0001, 0, null, 0, 1000) // UART enable
                val baudBytes = byteArrayOf(
                    (baud and 0xFF).toByte(), ((baud shr 8) and 0xFF).toByte(),
                    ((baud shr 16) and 0xFF).toByte(), ((baud shr 24) and 0xFF).toByte(),
                )
                conn.controlTransfer(0x41, 0x1E, 0, 0, baudBytes, 4, 1000) // SET_BAUDRATE
                // SET_LINE_CTL: data bits 8, parity, stop bits
                val lineCtl = (8 shl 8) or (parityBits shl 4) or (if (stopBits == 2) 2 else 0)
                conn.controlTransfer(0x41, 0x03, lineCtl, 0, null, 0, 1000)
            }
            0x0403 -> { // FTDI
                conn.controlTransfer(0x40, 0x00, 0, 0, null, 0, 1000) // reset
                // Baud divisor kasar untuk 9600..115200 (basis 3 MHz)
                val divisor = when (baud) {
                    2400 -> 0x04E2; 4800 -> 0x0271; 9600 -> 0x4138
                    19200 -> 0x809C; 38400 -> 0xC04E; 57600 -> 0x0034
                    115200 -> 0x001A; else -> 0x4138
                }
                conn.controlTransfer(0x40, 0x03, divisor and 0xFFFF, divisor shr 16, null, 0, 1000)
                val data = 8 or (parityBits shl 8) or ((if (stopBits == 2) 2 else 0) shl 11)
                conn.controlTransfer(0x40, 0x04, data, 0, null, 0, 1000)
            }
            0x1A86 -> { // CH340: inisialisasi + baud (rumus umum CH341)
                conn.controlTransfer(0x40, 0xA1, 0, 0, null, 0, 1000)
                conn.controlTransfer(0x40, 0x9A, 0x1312, 0xD982, null, 0, 1000)
                conn.controlTransfer(0x40, 0x9A, 0x0F2C, 0x0004, null, 0, 1000)
                val factor = 1532620800L / baud
                var divisor = 3
                var f = factor
                while (f > 0xFFF0 && divisor > 0) { f = f shr 3; divisor-- }
                f = 0x10000 - f
                val a = (f and 0xFF00) or divisor.toLong()
                val b = f and 0xFF
                conn.controlTransfer(0x40, 0x9A, 0x1312, a.toInt(), null, 0, 1000)
                conn.controlTransfer(0x40, 0x9A, 0x0F2C, b.toInt(), null, 0, 1000)
                // LCR: 8 data bit, parity, stop bit
                var lcr = 0x03 or 0x80
                if (parity == "E") lcr = lcr or 0x18
                if (parity == "O") lcr = lcr or 0x08
                if (stopBits == 2) lcr = lcr or 0x04
                conn.controlTransfer(0x40, 0x9A, 0x2518, lcr, null, 0, 1000)
            }
            else -> { /* PL2303/lainnya: baud bawaan adapter */ }
        }
    }

    private fun transact(frame: ByteArray, timeoutMs: Int): ByteArray {
        val conn = connection ?: throw Exception("USB belum dibuka.")
        val out = epOut ?: throw Exception("Endpoint OUT tidak ada.")
        val inn = epIn ?: throw Exception("Endpoint IN tidak ada.")
        // Buang sisa data lama.
        val flush = ByteArray(256)
        conn.bulkTransfer(inn, flush, flush.size, 30)
        val sent = conn.bulkTransfer(out, frame, frame.size, 1000)
        if (sent < 0) throw Exception("Gagal mengirim frame ke adapter USB.")
        val buf = ByteArray(256)
        val acc = mutableListOf<Byte>()
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            val remaining = (deadline - System.currentTimeMillis()).toInt().coerceAtLeast(1)
            val n = conn.bulkTransfer(inn, buf, buf.size, remaining)
            if (n > 0) {
                // FTDI menyisipkan 2 byte status di awal tiap paket.
                val start = if (device?.vendorId == 0x0403 && n > 2) 2 else 0
                for (i in start until n) acc.add(buf[i])
                // Frame Modbus utuh bila CRC cocok dan panjang masuk akal.
                if (acc.size >= 5 && crcOk(acc)) break
            } else if (acc.isNotEmpty()) {
                break
            }
        }
        if (acc.isEmpty()) throw Exception("Tidak ada respons dari sensor (timeout).")
        return acc.toByteArray()
    }

    private fun crcOk(data: List<Byte>): Boolean {
        var crc = 0xFFFF
        for (i in 0 until data.size - 2) {
            crc = crc xor (data[i].toInt() and 0xFF)
            repeat(8) { crc = if (crc and 1 != 0) (crc shr 1) xor 0xA001 else crc shr 1 }
        }
        val expected = (data[data.size - 2].toInt() and 0xFF) or
            ((data[data.size - 1].toInt() and 0xFF) shl 8)
        return crc == expected
    }

    private fun closeDevice() {
        try {
            iface?.let { connection?.releaseInterface(it) }
            connection?.close()
        } catch (_: Exception) {}
        connection = null; iface = null; epIn = null; epOut = null; device = null
    }
}
