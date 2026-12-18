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

// USB host untuk adapter USB-to-RS485 (CH340, CP210x, FTDI, PL2303).
// Bulk transfer langsung, tanpa library serial eksternal. Belum
// teruji di hardware nyata.
class MainActivity : FlutterActivity() {
    private var connection: UsbDeviceConnection? = null
    private var usbInterface: UsbInterface? = null
    private var endpointIn: UsbEndpoint? = null
    private var endpointOut: UsbEndpoint? = null
    private var device: UsbDevice? = null

    private val usbManager get() = getSystemService(Context.USB_SERVICE) as UsbManager

    private fun serialDevices(): List<UsbDevice> =
        usbManager.deviceList.values.filter {
            it.vendorId in intArrayOf(0x1A86, 0x10C4, 0x0403, 0x067B)
        }

    private fun deviceLabel(device: UsbDevice): String {
        val chip = when (device.vendorId) {
            0x1A86 -> "CH340"
            0x10C4 -> "CP210x"
            0x0403 -> "FTDI"
            0x067B -> "PL2303"
            else -> "USB serial"
        }
        return "$chip ${device.deviceName} (${"%04X".format(device.vendorId)}:${"%04X".format(device.productId)})"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val preferences = getSharedPreferences("settings", Context.MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sensor_modbus/settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getTheme" -> result.success(preferences.getString("theme", null))
                    "setTheme" -> {
                        preferences.edit()
                            .putString("theme", call.argument<String>("theme"))
                            .apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sensor_modbus/usb")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "list" -> result.success(serialDevices().map { deviceLabel(it) })
                    "open" -> {
                        val port = call.argument<String>("port") ?: ""
                        val baudRate = call.argument<Int>("baud") ?: 9600
                        val parity = call.argument<String>("parity") ?: "N"
                        val stopBits = call.argument<Int>("stopBits") ?: 1
                        thread {
                            try {
                                openDevice(port, baudRate, parity, stopBits)
                                runOnUiThread { result.success(null) }
                            } catch (error: Exception) {
                                runOnUiThread { result.error("USB", error.message, null) }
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
                                val response = transact(frame, timeout)
                                runOnUiThread { result.success(response) }
                            } catch (error: Exception) {
                                runOnUiThread { result.error("USB", error.message, null) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requestPermission(device: UsbDevice) {
        if (usbManager.hasPermission(device)) return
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
        val permissionIntent = PendingIntent.getBroadcast(
            this, 0, Intent(action).setPackage(packageName),
            PendingIntent.FLAG_MUTABLE,
        )
        usbManager.requestPermission(device, permissionIntent)
        latch.await(30, java.util.concurrent.TimeUnit.SECONDS)
        unregisterReceiver(receiver)
        if (!granted) throw Exception("Izin USB ditolak. Izinkan akses perangkat USB saat diminta Android.")
    }

    private fun openDevice(port: String, baudRate: Int, parity: String, stopBits: Int) {
        closeDevice()
        val device = serialDevices().firstOrNull { deviceLabel(it) == port }
            ?: serialDevices().firstOrNull()
            ?: throw Exception("Adapter USB-to-RS485 tidak ditemukan. Colokkan adapter lewat kabel OTG.")
        requestPermission(device)
        val connection = usbManager.openDevice(device)
            ?: throw Exception("Tidak bisa membuka perangkat USB.")
        // Adapter serial punya satu interface dengan endpoint bulk IN dan OUT.
        var foundInterface: UsbInterface? = null
        var foundEndpointIn: UsbEndpoint? = null
        var foundEndpointOut: UsbEndpoint? = null
        for (index in 0 until device.interfaceCount) {
            val candidateInterface = device.getInterface(index)
            var candidateIn: UsbEndpoint? = null
            var candidateOut: UsbEndpoint? = null
            for (endpointIndex in 0 until candidateInterface.endpointCount) {
                val endpoint = candidateInterface.getEndpoint(endpointIndex)
                if (endpoint.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                    if (endpoint.direction == UsbConstants.USB_DIR_IN) candidateIn = endpoint else candidateOut = endpoint
                }
            }
            if (candidateIn != null && candidateOut != null) {
                foundInterface = candidateInterface
                foundEndpointIn = candidateIn
                foundEndpointOut = candidateOut
                break
            }
        }
        val claimedInterface = foundInterface ?: throw Exception("Endpoint bulk serial tidak ditemukan pada adapter.")
        if (!connection.claimInterface(claimedInterface, true)) throw Exception("Gagal claim interface USB.")
        this.device = device
        this.connection = connection
        usbInterface = claimedInterface
        endpointIn = foundEndpointIn
        endpointOut = foundEndpointOut
        configureChip(device, connection, baudRate, parity, stopBits)
    }

    private fun configureChip(device: UsbDevice, connection: UsbDeviceConnection, baudRate: Int, parity: String, stopBits: Int) {
        val parityBits = when (parity) { "E" -> 2; "O" -> 1; else -> 0 }
        when (device.vendorId) {
            0x10C4 -> { // CP210x
                connection.controlTransfer(0x41, 0x00, 0x0001, 0, null, 0, 1000) // UART enable
                val baudBytes = byteArrayOf(
                    (baudRate and 0xFF).toByte(), ((baudRate shr 8) and 0xFF).toByte(),
                    ((baudRate shr 16) and 0xFF).toByte(), ((baudRate shr 24) and 0xFF).toByte(),
                )
                connection.controlTransfer(0x41, 0x1E, 0, 0, baudBytes, 4, 1000) // SET_BAUDRATE
                // SET_LINE_CTL: data bits 8, parity, stop bits
                val lineCtl = (8 shl 8) or (parityBits shl 4) or (if (stopBits == 2) 2 else 0)
                connection.controlTransfer(0x41, 0x03, lineCtl, 0, null, 0, 1000)
            }
            0x0403 -> { // FTDI
                connection.controlTransfer(0x40, 0x00, 0, 0, null, 0, 1000) // reset
                // Baud divisor kasar untuk 9600..115200 (basis 3 MHz)
                val divisor = when (baudRate) {
                    2400 -> 0x04E2; 4800 -> 0x0271; 9600 -> 0x4138
                    19200 -> 0x809C; 38400 -> 0xC04E; 57600 -> 0x0034
                    115200 -> 0x001A; else -> 0x4138
                }
                connection.controlTransfer(0x40, 0x03, divisor and 0xFFFF, divisor shr 16, null, 0, 1000)
                val lineFormat = 8 or (parityBits shl 8) or ((if (stopBits == 2) 2 else 0) shl 11)
                connection.controlTransfer(0x40, 0x04, lineFormat, 0, null, 0, 1000)
            }
            0x1A86 -> { // CH340: inisialisasi + baudRate (rumus umum CH341)
                connection.controlTransfer(0x40, 0xA1, 0, 0, null, 0, 1000)
                connection.controlTransfer(0x40, 0x9A, 0x1312, 0xD982, null, 0, 1000)
                connection.controlTransfer(0x40, 0x9A, 0x0F2C, 0x0004, null, 0, 1000)
                var factor = 1532620800L / baudRate
                var prescaler = 3
                while (factor > 0xFFF0 && prescaler > 0) {
                    factor = factor shr 3
                    prescaler--
                }
                factor = 0x10000 - factor
                val highByte = (factor and 0xFF00) or prescaler.toLong()
                val lowByte = factor and 0xFF
                connection.controlTransfer(0x40, 0x9A, 0x1312, highByte.toInt(), null, 0, 1000)
                connection.controlTransfer(0x40, 0x9A, 0x0F2C, lowByte.toInt(), null, 0, 1000)
                // LCR: 8 data bit, parity, stop bit
                var lineControl = 0x03 or 0x80
                if (parity == "E") lineControl = lineControl or 0x18
                if (parity == "O") lineControl = lineControl or 0x08
                if (stopBits == 2) lineControl = lineControl or 0x04
                connection.controlTransfer(0x40, 0x9A, 0x2518, lineControl, null, 0, 1000)
            }
            // PL2303 dan lainnya memakai baud bawaan adapter.
            else -> Unit
        }
    }

    private fun transact(frame: ByteArray, timeoutMs: Int): ByteArray {
        val connection = connection ?: throw Exception("USB belum dibuka.")
        val endpointOut = endpointOut ?: throw Exception("Endpoint OUT tidak ada.")
        val endpointIn = endpointIn ?: throw Exception("Endpoint IN tidak ada.")
        // Buang sisa byte dari transaksi sebelumnya.
        val staleBytes = ByteArray(256)
        connection.bulkTransfer(endpointIn, staleBytes, staleBytes.size, 30)
        val sent = connection.bulkTransfer(endpointOut, frame, frame.size, 1000)
        if (sent < 0) throw Exception("Gagal mengirim frame ke adapter USB.")
        val readBuffer = ByteArray(256)
        val received = mutableListOf<Byte>()
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            val remaining = (deadline - System.currentTimeMillis()).toInt().coerceAtLeast(1)
            val bytesRead = connection.bulkTransfer(endpointIn, readBuffer, readBuffer.size, remaining)
            if (bytesRead > 0) {
                // FTDI menyisipkan 2 byte status di awal tiap paket.
                val firstDataByte = if (device?.vendorId == 0x0403 && bytesRead > 2) 2 else 0
                for (index in firstDataByte until bytesRead) received.add(readBuffer[index])
                // Frame Modbus utuh bila CRC cocok dan panjang masuk akal.
                if (received.size >= 5 && hasValidCrc(received)) break
            } else if (received.isNotEmpty()) {
                break
            }
        }
        if (received.isEmpty()) throw Exception("Tidak ada respons dari sensor (timeout).")
        return received.toByteArray()
    }

    private fun hasValidCrc(frame: List<Byte>): Boolean {
        var crc = 0xFFFF
        for (index in 0 until frame.size - 2) {
            crc = crc xor (frame[index].toInt() and 0xFF)
            repeat(8) { crc = if (crc and 1 != 0) (crc shr 1) xor 0xA001 else crc shr 1 }
        }
        val sentCrc = (frame[frame.size - 2].toInt() and 0xFF) or
            ((frame[frame.size - 1].toInt() and 0xFF) shl 8)
        return crc == sentCrc
    }

    private fun closeDevice() {
        try {
            usbInterface?.let { connection?.releaseInterface(it) }
            connection?.close()
        } catch (_: Exception) {}
        connection = null
        usbInterface = null
        endpointIn = null
        endpointOut = null
        device = null
    }
}
