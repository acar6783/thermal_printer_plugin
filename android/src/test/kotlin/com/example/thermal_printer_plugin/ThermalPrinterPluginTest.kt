package com.example.thermal_printer_plugin

import android.bluetooth.BluetoothManager
import android.content.Context
import org.mockito.Mockito
import kotlin.test.Test
import kotlin.test.assertFalse

internal class ThermalPrinterPluginTest {
    @Test
    fun printerManager_isDisconnectedByDefault() {
        val context = Mockito.mock(Context::class.java)
        Mockito.`when`(context.applicationContext).thenReturn(context)
        Mockito.`when`(context.getSystemService(BluetoothManager::class.java)).thenReturn(null)

        val manager = PrinterManager(context)

        assertFalse(manager.isConnected())
    }
}
