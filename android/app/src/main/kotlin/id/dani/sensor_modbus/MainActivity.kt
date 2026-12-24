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
    // Satu operasi USB pada satu waktu. Close dari UI di tengah
    // bulkTransfer thread lain bisa crash native.
    private val usbLock = Any()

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
                    "getParameters" ->
                        result.success(preferences.getString("parameters", null))
                    "setParameters" -> {
                        preferences.edit()
                            .putString(
                                "parameters",
                                call.argument<String>("parameters"),
                            )
                            .apply()
                        result.success(null)
                    }
                    "getAssignments" ->
                        result.success(preferences.getString("assignments", null))
                    "setAssignments" -> {
                        preferences.edit()
                            .putString(
                                "assignments",
                                call.argument<String>("assignments"),
                            )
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
                                synchronized(usbLock) { openDevice(port, baudRate, parity, stopBits) }
                                runOnUiThread { result.success(null) }
                            } catch (error: Exception) {
                                runOnUiThread { result.error("USB", error.message, null) }
                            }
                        }
                    }
                    "close" -> {
                        synchronized(usbLock) { closeDevice() }
                        result.success(null)
                    }
                    "transact" -> {
                        val frame = call.argument<ByteArray>("frame") ?: ByteArray(0)
                        val timeout = call.argument<Int>("timeoutMs") ?: 800
                        thread {
                            try {
                                val response = synchronized(usbLock) { transact(frame, timeout) }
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
        // Broadcast izin USB dikirim sistem lewat PendingIntent;
        // RECEIVER_NOT_EXPORTED di Android 13+ membuat callback
        // tidak pernah sampai dan open menggantung 30 detik.
        val flags = if (Build.VERSION.SDK_INT >= 33) Context.RECEIVER_EXPORTED else 0
        registerReceiver(receiver, IntentFilter(action), flags)
        val permissionIntent = PendingIntent.getBroadcast(
            this, 0, Intent(action).setPackage(packageName),
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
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
                // SET_MHS: DTR tinggi, RTS rendah. RTS tinggi terus
                // mengunci adapter RS485 di mode kirim.
                connection.controlTransfer(0x41, 0x07, 0x0301, 0, null, 0, 1000)
                connection.controlTransfer(0x41, 0x12, 0x000F, 0, null, 0, 1000) // purge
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
                // Modem control: DTR tinggi RTS rendah, latency 1 ms
                // supaya respons pendek tidak tertahan di chip.
                connection.controlTransfer(0x40, 0x01, 0x0301, 0, null, 0, 1000)
                connection.controlTransfer(0x40, 0x09, 1, 0, null, 0, 1000)
                connection.controlTransfer(0x40, 0x00, 1, 0, null, 0, 1000) // purge RX
                connection.controlTransfer(0x40, 0x00, 2, 0, null, 0, 1000) // purge TX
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
                // DTR tinggi RTS rendah: request 0xA4, bit
                // aktif-rendah DTR=bit5, RTS=bit6.
                connection.controlTransfer(0x40, 0xA4, (0xFF xor 0x20), 0, null, 0, 1000)
            }
            0x067B -> { // PL2303
                // Urutan inisialisasi vendor dari driver kernel Linux;
                // tanpa ini chip diam walau endpoint terbuka.
                val one = ByteArray(1)
                fun vendorRead(value: Int, index: Int) =
                    connection.controlTransfer(0xC0, 0x01, value, index, one, 1, 1000)
                fun vendorWrite(value: Int, index: Int) =
                    connection.controlTransfer(0x40, 0x01, value, index, null, 0, 1000)
                vendorRead(0x8484, 0)
                vendorWrite(0x0404, 0)
                vendorRead(0x8484, 0)
                vendorRead(0x8383, 0)
                vendorRead(0x8484, 0)
                vendorWrite(0x0404, 1)
                vendorRead(0x8484, 0)
                vendorRead(0x8383, 0)
                vendorWrite(0, 1)
                vendorWrite(1, 0)
                vendorWrite(2, 0x44)
                // SET_LINE_CODING: baud LE, stop, parity, data bits.
                val lineCoding = byteArrayOf(
                    (baudRate and 0xFF).toByte(), ((baudRate shr 8) and 0xFF).toByte(),
                    ((baudRate shr 16) and 0xFF).toByte(), ((baudRate shr 24) and 0xFF).toByte(),
                    (if (stopBits == 2) 2 else 0).toByte(),
                    parityBits.toByte(),
                    8,
                )
                val coded = connection.controlTransfer(0x21, 0x20, 0, 0, lineCoding, lineCoding.size, 1000)
                if (coded < 0) throw Exception("Gagal mengatur baud PL2303 ke $baudRate.")
                // SET_CONTROL_LINE_STATE: DTR tinggi, RTS rendah.
                connection.controlTransfer(0x21, 0x22, 0x01, 0, null, 0, 1000)
            }
            else -> Unit
        }
    }

    private fun transact(frame: ByteArray, timeoutMs: Int): ByteArray {
        val connection = connection ?: throw Exception("USB belum dibuka.")
        val endpointOut = endpointOut ?: throw Exception("Endpoint OUT tidak ada.")
        val endpointIn = endpointIn ?: throw Exception("Endpoint IN tidak ada.")
        // Buang sisa byte transaksi sebelumnya sampai bus sepi.
        val staleBytes = ByteArray(256)
        while (connection.bulkTransfer(endpointIn, staleBytes, staleBytes.size, 30) > 0) {
            // lanjut menguras
        }
        val sent = connection.bulkTransfer(endpointOut, frame, frame.size, 1000)
        if (sent != frame.size) {
            throw Exception("Gagal mengirim frame ke adapter USB (terkirim $sent/${frame.size} byte).")
        }
        val readBuffer = ByteArray(256)
        val received = mutableListOf<Byte>()
        val deadline = System.currentTimeMillis() + timeoutMs
        var lastDataAt = System.currentTimeMillis()
        while (System.currentTimeMillis() < deadline) {
            val remaining = (deadline - System.currentTimeMillis()).toInt().coerceAtLeast(1)
            // Baca pendek berulang: bulkTransfer Android dengan
            // timeout panjang bisa menelan frame parsial, dan jeda
            // antar-byte RTU perlu diamati untuk akhir frame.
            val bytesRead = connection.bulkTransfer(
                endpointIn, readBuffer, readBuffer.size, minOf(remaining, 60),
            )
            if (bytesRead > 0) {
                // FTDI menyisipkan 2 byte status di awal tiap paket,
                // termasuk paket yang isinya hanya status itu.
                val firstDataByte = if (device?.vendorId == 0x0403) minOf(2, bytesRead) else 0
                for (index in firstDataByte until bytesRead) received.add(readBuffer[index])
                if (bytesRead > firstDataByte) lastDataAt = System.currentTimeMillis()
                val body = stripEcho(received, frame)
                if (body.size >= 5 && hasValidCrc(body)) return body.toByteArray()
                if (received.size > 512) break
            } else if (received.isNotEmpty() &&
                System.currentTimeMillis() - lastDataAt >= 60
            ) {
                break
            }
        }
        val body = stripEcho(received, frame)
        if (body.isEmpty()) {
            throw Exception(
                "Tidak ada respons dari sensor (timeout ${timeoutMs}ms). " +
                    "Periksa kabel A/B, power, slave ID, dan baud/parity/stop bit.",
            )
        }
        if (!hasValidCrc(body)) {
            val hex = body.joinToString(" ") { "%02X".format(it.toInt() and 0xFF) }
            throw Exception("Respons sensor tidak utuh/CRC salah, byte diterima: $hex")
        }
        return body.toByteArray()
    }

    // Adapter RS485 sering menggemakan frame TX. Echo dibuang
    // supaya yang diparsing hanya respons sensornya; echo saja
    // bukan respons.
    private fun stripEcho(received: List<Byte>, frame: ByteArray): List<Byte> {
        if (received.size <= frame.size) {
            val isEchoPrefix = received.indices.all { received[it] == frame[it] }
            return if (isEchoPrefix) emptyList() else received
        }
        val startsWithEcho = frame.indices.all { received[it] == frame[it] }
        return if (startsWithEcho) received.drop(frame.size) else received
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
