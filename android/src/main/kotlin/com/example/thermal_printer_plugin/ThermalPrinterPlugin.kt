package com.example.thermal_printer_plugin

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class ThermalPrinterPlugin :
    FlutterPlugin,
    MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private lateinit var printerManager: PrinterManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        printerManager = PrinterManager(context)
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "thermal_printer_plugin")
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(
        call: MethodCall,
        result: Result
    ) {
        when (call.method) {
            "connect" -> {
                val macAddress = call.argument<String>("macAddress")
                if (macAddress.isNullOrBlank()) {
                    postError(result, "INVALID_ARGUMENT", "macAddress is required")
                    return
                }

                execute(result) {
                    printerManager.connect(macAddress)
                }
            }

            "getBondedDevices" -> execute(result) {
                printerManager.getBondedDevices()
            }

            "scanDevices" -> {
                val timeoutSeconds = call.argument<Int>("timeoutSeconds") ?: 8
                execute(result) {
                    printerManager.scanDevices(timeoutSeconds)
                }
            }

            "pairDevice" -> {
                val macAddress = call.argument<String>("macAddress")
                if (macAddress.isNullOrBlank()) {
                    postError(result, "INVALID_ARGUMENT", "macAddress is required")
                    return
                }

                execute(result) {
                    printerManager.pairDevice(macAddress)
                }
            }

            "disconnect" -> execute(result) {
                printerManager.disconnect()
            }

            "isConnected" -> execute(result) {
                printerManager.isConnected()
            }

            "printText" -> {
                val text = call.argument<String>("text")
                if (text == null) {
                    postError(result, "INVALID_ARGUMENT", "text is required")
                    return
                }

                execute(result) {
                    printerManager.printText(text)
                }
            }

            "printBytes" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null) {
                    postError(result, "INVALID_ARGUMENT", "bytes is required")
                    return
                }

                execute(result) {
                    printerManager.printBytes(bytes)
                }
            }

            else -> result.notImplemented()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        printerManager.close()
        executor.shutdownNow()
    }

    private fun execute(result: Result, action: () -> Any) {
        executor.execute {
            try {
                postSuccess(result, action())
            } catch (exception: IllegalArgumentException) {
                postError(result, "INVALID_ARGUMENT", exception.message)
            } catch (exception: SecurityException) {
                postError(result, "PERMISSION_DENIED", exception.message)
            } catch (exception: IllegalStateException) {
                val message = exception.message ?: "Printer state error"
                val code = when {
                    message.contains("Bluetooth is disabled", ignoreCase = true) -> "BLUETOOTH_DISABLED"
                    message.contains("not supported", ignoreCase = true) -> "BLUETOOTH_UNAVAILABLE"
                    else -> "PRINTER_STATE_ERROR"
                }
                postError(result, code, message)
            } catch (exception: Exception) {
                postError(result, "PRINTER_ERROR", exception.message)
            }
        }
    }

    private fun postSuccess(result: Result, value: Any?) {
        mainHandler.post {
            result.success(value)
        }
    }

    private fun postError(result: Result, code: String, message: String?) {
        mainHandler.post {
            result.error(code, message ?: "Unexpected printer error", null)
        }
    }
}
