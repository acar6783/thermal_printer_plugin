import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'dart:typed_data';

import 'thermal_printer_device.dart';
import 'thermal_printer_plugin_platform_interface.dart';

/// An implementation of [ThermalPrinterPluginPlatform] that uses method channels.
class MethodChannelThermalPrinterPlugin extends ThermalPrinterPluginPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('thermal_printer_plugin');

  @override
  Future<bool> connect(String macAddress) async {
    final result = await methodChannel.invokeMethod<bool>('connect', {
      'macAddress': macAddress,
    });
    return result ?? false;
  }

  @override
  Future<List<ThermalPrinterDevice>> getBondedDevices() async {
    final result =
        await methodChannel.invokeListMethod<Map<Object?, Object?>>(
          'getBondedDevices',
        ) ??
        const <Map<Object?, Object?>>[];

    return result.map(ThermalPrinterDevice.fromMap).toList(growable: false);
  }

  @override
  Future<List<ThermalPrinterDevice>> scanDevices({
    int timeoutSeconds = 8,
  }) async {
    final result =
        await methodChannel.invokeListMethod<Map<Object?, Object?>>(
          'scanDevices',
          {'timeoutSeconds': timeoutSeconds},
        ) ??
        const <Map<Object?, Object?>>[];

    return result.map(ThermalPrinterDevice.fromMap).toList(growable: false);
  }

  @override
  Future<bool> pairDevice(String macAddress) async {
    final result = await methodChannel.invokeMethod<bool>('pairDevice', {
      'macAddress': macAddress,
    });
    return result ?? false;
  }

  @override
  Future<bool> disconnect() async {
    final result = await methodChannel.invokeMethod<bool>('disconnect');
    return result ?? false;
  }

  @override
  Future<bool> isConnected() async {
    final result = await methodChannel.invokeMethod<bool>('isConnected');
    return result ?? false;
  }

  @override
  Future<bool> printText(String text) async {
    final result = await methodChannel.invokeMethod<bool>('printText', {
      'text': text,
    });
    return result ?? false;
  }

  @override
  Future<bool> printBytes(Uint8List bytes) async {
    final result = await methodChannel.invokeMethod<bool>('printBytes', {
      'bytes': bytes,
    });
    return result ?? false;
  }
}
