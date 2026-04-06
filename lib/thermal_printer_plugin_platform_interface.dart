import 'dart:typed_data';

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'thermal_printer_device.dart';
import 'thermal_printer_plugin_method_channel.dart';

abstract class ThermalPrinterPluginPlatform extends PlatformInterface {
  /// Constructs a ThermalPrinterPluginPlatform.
  ThermalPrinterPluginPlatform() : super(token: _token);

  static final Object _token = Object();

  static ThermalPrinterPluginPlatform _instance =
      MethodChannelThermalPrinterPlugin();

  /// The default instance of [ThermalPrinterPluginPlatform] to use.
  ///
  /// Defaults to [MethodChannelThermalPrinterPlugin].
  static ThermalPrinterPluginPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [ThermalPrinterPluginPlatform] when
  /// they register themselves.
  static set instance(ThermalPrinterPluginPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<bool> connect(String macAddress) {
    throw UnimplementedError('connect() has not been implemented.');
  }

  Future<List<ThermalPrinterDevice>> getBondedDevices() {
    throw UnimplementedError('getBondedDevices() has not been implemented.');
  }

  Future<List<ThermalPrinterDevice>> scanDevices({int timeoutSeconds = 8}) {
    throw UnimplementedError('scanDevices() has not been implemented.');
  }

  Future<bool> pairDevice(String macAddress) {
    throw UnimplementedError('pairDevice() has not been implemented.');
  }

  Future<bool> disconnect() {
    throw UnimplementedError('disconnect() has not been implemented.');
  }

  Future<bool> isConnected() {
    throw UnimplementedError('isConnected() has not been implemented.');
  }

  Future<bool> printText(String text) {
    throw UnimplementedError('printText() has not been implemented.');
  }

  Future<bool> printBytes(Uint8List bytes) {
    throw UnimplementedError('printBytes() has not been implemented.');
  }
}
