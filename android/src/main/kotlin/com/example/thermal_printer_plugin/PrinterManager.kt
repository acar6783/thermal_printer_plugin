package com.example.thermal_printer_plugin

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import java.io.IOException
import java.io.OutputStream
import java.util.LinkedHashMap
import java.util.Locale
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

internal class PrinterManager(context: Context) {
    private val appContext = context.applicationContext
    private val bluetoothManager = appContext.getSystemService(BluetoothManager::class.java)
    private val connectionLock = Any()

    private var socket: BluetoothSocket? = null
    private var outputStream: OutputStream? = null
    private var connectedMacAddress: String? = null

    private val sppUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

    fun connect(macAddress: String): Boolean = synchronized(connectionLock) {
        ensureBluetoothPermission()

        if (!BluetoothAdapter.checkBluetoothAddress(macAddress)) {
            throw IllegalArgumentException("macAddress must be a valid Bluetooth MAC address")
        }

        val normalizedMac = macAddress.uppercase(Locale.US)
        if (isConnected() && connectedMacAddress == normalizedMac) {
            return true
        }

        disconnectInternal()

        val adapter = bluetoothManager?.adapter
            ?: throw IllegalStateException("Bluetooth is not supported on this device")

        if (!adapter.isEnabled) {
            throw IllegalStateException("Bluetooth is disabled")
        }

        val device = adapter.getRemoteDevice(normalizedMac)

        adapter.cancelDiscovery()

        val newSocket = connectToDevice(device)
        socket = newSocket
        outputStream = newSocket.outputStream
        connectedMacAddress = normalizedMac
        true
    }

    fun getBondedDevices(): List<Map<String, Any>> = synchronized(connectionLock) {
        ensureBluetoothPermission()

        val adapter = bluetoothManager?.adapter
            ?: throw IllegalStateException("Bluetooth is not supported on this device")

        if (!adapter.isEnabled) {
            throw IllegalStateException("Bluetooth is disabled")
        }

        adapter.bondedDevices
            .sortedWith(compareBy({ it.name ?: "" }, { it.address ?: "" }))
            .map { device ->
                mapOf(
                    "name" to (device.name ?: "Unknown printer"),
                    "macAddress" to device.address,
                    "isBonded" to true,
                )
            }
    }

    fun scanDevices(timeoutSeconds: Int): List<Map<String, Any>> = synchronized(connectionLock) {
        ensureScanPermission()

        val adapter = bluetoothManager?.adapter
            ?: throw IllegalStateException("Bluetooth is not supported on this device")

        if (!adapter.isEnabled) {
            throw IllegalStateException("Bluetooth is disabled")
        }

        val timeoutMillis = timeoutSeconds.coerceIn(3, 12) * 1000L
        val discovered = LinkedHashMap<String, MutableMap<String, Any>>()

        adapter.bondedDevices.forEach { device ->
            discovered[device.address] = mutableMapOf(
                "name" to (device.name ?: "Unknown printer"),
                "macAddress" to device.address,
                "isBonded" to true,
            )
        }

        val finishedLatch = CountDownLatch(1)
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                when (intent?.action) {
                    BluetoothDevice.ACTION_FOUND -> {
                        val device = getBluetoothDeviceFromIntent(intent)
                        if (device != null && BluetoothAdapter.checkBluetoothAddress(device.address)) {
                            discovered[device.address] = mutableMapOf(
                                "name" to (device.name ?: "Unknown printer"),
                                "macAddress" to device.address,
                                "isBonded" to (device.bondState == BluetoothDevice.BOND_BONDED),
                            )
                        }
                    }

                    BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
                        finishedLatch.countDown()
                    }
                }
            }
        }

        val filter = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_FOUND)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
        }

        registerReceiverCompat(receiver, filter)

        val bleDone = CountDownLatch(1)
        val bleScanner = adapter.bluetoothLeScanner
        val bleCallback = if (bleScanner == null) {
            bleDone.countDown()
            null
        } else {
            object : ScanCallback() {
                override fun onScanResult(callbackType: Int, result: ScanResult) {
                    val device = result.device ?: return
                    val address = device.address ?: return
                    if (!BluetoothAdapter.checkBluetoothAddress(address)) {
                        return
                    }

                    discovered[address] = mutableMapOf(
                        "name" to (device.name ?: "Unknown printer"),
                        "macAddress" to address,
                        "isBonded" to (device.bondState == BluetoothDevice.BOND_BONDED),
                    )
                }

                override fun onBatchScanResults(results: MutableList<ScanResult>) {
                    results.forEach { onScanResult(0, it) }
                }

                override fun onScanFailed(errorCode: Int) {
                    bleDone.countDown()
                }
            }
        }

        try {
            if (adapter.isDiscovering) {
                adapter.cancelDiscovery()
            }

            if (!adapter.startDiscovery()) {
                throw IllegalStateException("Bluetooth discovery could not be started")
            }

            try {
                bleScanner?.startScan(bleCallback)
            } catch (_: Exception) {
                bleDone.countDown()
            }

            val deadline = System.currentTimeMillis() + timeoutMillis
            finishedLatch.await(timeoutMillis, TimeUnit.MILLISECONDS)

            val remaining = (deadline - System.currentTimeMillis()).coerceAtLeast(0)
            if (bleCallback != null) {
                bleDone.await(remaining, TimeUnit.MILLISECONDS)
            }
        } finally {
            try {
                adapter.cancelDiscovery()
            } catch (_: Exception) {
            }

            try {
                if (bleCallback != null) {
                    bleScanner?.stopScan(bleCallback)
                }
            } catch (_: Exception) {
            }

            try {
                appContext.unregisterReceiver(receiver)
            } catch (_: Exception) {
            }
        }

        return discovered.values
            .sortedWith(compareBy({ it["name"] as String }, { it["macAddress"] as String }))
            .map { it.toMap() }
    }

    fun pairDevice(macAddress: String): Boolean = synchronized(connectionLock) {
        ensureBluetoothPermission()

        if (!BluetoothAdapter.checkBluetoothAddress(macAddress)) {
            throw IllegalArgumentException("macAddress must be a valid Bluetooth MAC address")
        }

        val adapter = bluetoothManager?.adapter
            ?: throw IllegalStateException("Bluetooth is not supported on this device")

        if (!adapter.isEnabled) {
            throw IllegalStateException("Bluetooth is disabled")
        }

        val normalizedMac = macAddress.uppercase(Locale.US)
        val device = adapter.getRemoteDevice(normalizedMac)
        if (device.bondState == BluetoothDevice.BOND_BONDED) {
            return true
        }

        val bondLatch = CountDownLatch(1)
        var bonded = false

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != BluetoothDevice.ACTION_BOND_STATE_CHANGED) {
                    return
                }

                val changedDevice = getBluetoothDeviceFromIntent(intent) ?: return
                if (changedDevice.address != normalizedMac) {
                    return
                }

                val state = intent.getIntExtra(
                    BluetoothDevice.EXTRA_BOND_STATE,
                    BluetoothDevice.ERROR,
                )

                if (state == BluetoothDevice.BOND_BONDED) {
                    bonded = true
                    bondLatch.countDown()
                } else if (state == BluetoothDevice.BOND_NONE) {
                    bonded = false
                    bondLatch.countDown()
                }
            }
        }

        registerReceiverCompat(receiver, IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED))

        try {
            val started = device.createBond()
            if (!started && device.bondState != BluetoothDevice.BOND_BONDING) {
                throw IllegalStateException("Pairing could not be started")
            }

            if (device.bondState == BluetoothDevice.BOND_BONDED) {
                return true
            }

            bondLatch.await(20, TimeUnit.SECONDS)
            return bonded || device.bondState == BluetoothDevice.BOND_BONDED
        } finally {
            try {
                appContext.unregisterReceiver(receiver)
            } catch (_: Exception) {
            }
        }
    }

    fun disconnect(): Boolean = synchronized(connectionLock) {
        disconnectInternal()
        true
    }

    fun isConnected(): Boolean = synchronized(connectionLock) {
        socket?.isConnected == true && outputStream != null
    }

    fun printText(text: String): Boolean {
        val payload = if (text.endsWith("\n")) text else "$text\n"
        return printBytes(payload.toByteArray(Charsets.UTF_8))
    }

    fun printBytes(bytes: ByteArray): Boolean = synchronized(connectionLock) {
        if (bytes.isEmpty()) {
            return true
        }

        val activeSocket = socket
        val stream = outputStream
        if (activeSocket?.isConnected != true || stream == null) {
            throw IllegalStateException("Printer is not connected")
        }

        writeChunked(stream, bytes)
        true
    }

    fun close() {
        synchronized(connectionLock) {
            disconnectInternal()
        }
    }

    private fun connectToDevice(device: BluetoothDevice): BluetoothSocket {
        var lastError: IOException? = null

        for (socketFactory in listOf<(BluetoothDevice) -> BluetoothSocket>(
            { target -> target.createInsecureRfcommSocketToServiceRecord(sppUuid) },
            { target -> target.createRfcommSocketToServiceRecord(sppUuid) },
        )) {
            val candidate = socketFactory(device)
            try {
                candidate.connect()
                return candidate
            } catch (exception: IOException) {
                lastError = exception
                try {
                    candidate.close()
                } catch (_: IOException) {
                }
            }
        }

        throw IOException(lastError?.message ?: "Unable to connect to printer")
    }

    private fun writeChunked(stream: OutputStream, bytes: ByteArray) {
        val chunkSize = 512
        var offset = 0

        while (offset < bytes.size) {
            val length = minOf(chunkSize, bytes.size - offset)
            stream.write(bytes, offset, length)
            stream.flush()
            offset += length

            if (offset < bytes.size) {
                try {
                    Thread.sleep(20)
                } catch (exception: InterruptedException) {
                    Thread.currentThread().interrupt()
                    throw IOException("Print job interrupted", exception)
                }
            }
        }
    }

    private fun disconnectInternal() {
        try {
            outputStream?.flush()
        } catch (_: IOException) {
        }

        try {
            outputStream?.close()
        } catch (_: IOException) {
        }

        try {
            socket?.close()
        } catch (_: IOException) {
        }

        outputStream = null
        socket = null
        connectedMacAddress = null
    }

    private fun ensureBluetoothPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return
        }

        val granted = ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.BLUETOOTH_CONNECT,
        ) == PackageManager.PERMISSION_GRANTED

        if (!granted) {
            throw SecurityException("BLUETOOTH_CONNECT permission is required before using the printer")
        }
    }

    private fun ensureScanPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val scanGranted = ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.BLUETOOTH_SCAN,
            ) == PackageManager.PERMISSION_GRANTED
            val connectGranted = ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.BLUETOOTH_CONNECT,
            ) == PackageManager.PERMISSION_GRANTED

            if (!scanGranted || !connectGranted) {
                throw SecurityException("BLUETOOTH_SCAN and BLUETOOTH_CONNECT permissions are required for scanning")
            }
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val locationGranted = ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.ACCESS_FINE_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED

            if (!locationGranted) {
                throw SecurityException("ACCESS_FINE_LOCATION permission is required for scanning on Android 11 and below")
            }
        }
    }

    private fun registerReceiverCompat(receiver: BroadcastReceiver, filter: IntentFilter) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            appContext.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            appContext.registerReceiver(receiver, filter)
        }
    }

    private fun getBluetoothDeviceFromIntent(intent: Intent): BluetoothDevice? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }
    }
}