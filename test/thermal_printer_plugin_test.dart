import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:thermal_printer_plugin/thermal_printer_plugin.dart';
import 'package:thermal_printer_plugin/thermal_printer_device.dart';
import 'package:thermal_printer_plugin/thermal_printer_plugin_method_channel.dart';
import 'package:thermal_printer_plugin/thermal_printer_plugin_platform_interface.dart';
import 'dart:typed_data';

class MockThermalPrinterPluginPlatform
    with MockPlatformInterfaceMixin
    implements ThermalPrinterPluginPlatform {
  @override
  Future<bool> connect(String macAddress) =>
      Future.value(macAddress == 'AA:BB:CC:DD:EE:FF');

  @override
  Future<List<ThermalPrinterDevice>> getBondedDevices() => Future.value(const [
    ThermalPrinterDevice(
      name: 'Demo Printer',
      macAddress: 'AA:BB:CC:DD:EE:FF',
      isBonded: true,
    ),
  ]);

  @override
  Future<List<ThermalPrinterDevice>> scanDevices({int timeoutSeconds = 8}) =>
      Future.value(const [
        ThermalPrinterDevice(
          name: 'Scanned Printer',
          macAddress: '11:22:33:44:55:66',
          isBonded: false,
        ),
      ]);

  @override
  Future<bool> pairDevice(String macAddress) =>
      Future.value(macAddress == '11:22:33:44:55:66');

  @override
  Future<bool> disconnect() => Future.value(true);

  @override
  Future<bool> isConnected() => Future.value(true);

  @override
  Future<bool> printBytes(Uint8List bytes) => Future.value(bytes.isNotEmpty);

  @override
  Future<bool> printText(String text) => Future.value(text.isNotEmpty);
}

void main() {
  final ThermalPrinterPluginPlatform initialPlatform =
      ThermalPrinterPluginPlatform.instance;

  test('$MethodChannelThermalPrinterPlugin is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelThermalPrinterPlugin>());
  });

  test('connect delegates to the platform instance', () async {
    final thermalPrinterPlugin = ThermalPrinterPlugin();
    final fakePlatform = MockThermalPrinterPluginPlatform();
    ThermalPrinterPluginPlatform.instance = fakePlatform;

    expect(
      (await thermalPrinterPlugin.getBondedDevices()).single.macAddress,
      'AA:BB:CC:DD:EE:FF',
    );
    expect(
      (await thermalPrinterPlugin.scanDevices()).single.macAddress,
      '11:22:33:44:55:66',
    );
    expect(await thermalPrinterPlugin.pairDevice('11:22:33:44:55:66'), isTrue);
    expect(await thermalPrinterPlugin.connect('AA:BB:CC:DD:EE:FF'), isTrue);
    expect(await thermalPrinterPlugin.isConnected(), isTrue);
    expect(await thermalPrinterPlugin.printText('TEST'), isTrue);
    expect(
      await thermalPrinterPlugin.printBytes(Uint8List.fromList([0x1B, 0x40])),
      isTrue,
    );
    expect(await thermalPrinterPlugin.disconnect(), isTrue);
  });
}
