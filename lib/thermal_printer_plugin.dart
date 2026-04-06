import 'dart:typed_data';

import 'thermal_printer_device.dart';
import 'thermal_printer_plugin_platform_interface.dart';

export 'thermal_printer_device.dart';

class ThermalPrinterPlugin {
  Future<bool> connect(String macAddress) {
    return ThermalPrinterPluginPlatform.instance.connect(macAddress);
  }

  Future<List<ThermalPrinterDevice>> getBondedDevices() {
    return ThermalPrinterPluginPlatform.instance.getBondedDevices();
  }

  Future<List<ThermalPrinterDevice>> scanDevices({int timeoutSeconds = 8}) {
    return ThermalPrinterPluginPlatform.instance.scanDevices(
      timeoutSeconds: timeoutSeconds,
    );
  }

  Future<bool> pairDevice(String macAddress) {
    return ThermalPrinterPluginPlatform.instance.pairDevice(macAddress);
  }

  Future<bool> disconnect() {
    return ThermalPrinterPluginPlatform.instance.disconnect();
  }

  Future<bool> isConnected() {
    return ThermalPrinterPluginPlatform.instance.isConnected();
  }

  Future<bool> printText(String text) {
    return ThermalPrinterPluginPlatform.instance.printText(text);
  }

  Future<bool> printBytes(Uint8List bytes) {
    return ThermalPrinterPluginPlatform.instance.printBytes(bytes);
  }
}
