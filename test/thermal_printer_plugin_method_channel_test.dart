import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thermal_printer_plugin/thermal_printer_device.dart';
import 'package:thermal_printer_plugin/thermal_printer_plugin_method_channel.dart';
import 'dart:typed_data';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platform = MethodChannelThermalPrinterPlugin();
  const MethodChannel channel = MethodChannel('thermal_printer_plugin');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          switch (methodCall.method) {
            case 'connect':
              return (methodCall.arguments
                      as Map<Object?, Object?>)['macAddress'] ==
                  'AA:BB:CC:DD:EE:FF';
            case 'getBondedDevices':
              return [
                {
                  'name': 'Demo Printer',
                  'macAddress': 'AA:BB:CC:DD:EE:FF',
                  'isBonded': true,
                },
              ];
            case 'scanDevices':
              return [
                {
                  'name': 'Scanned Printer',
                  'macAddress': '11:22:33:44:55:66',
                  'isBonded': false,
                },
              ];
            case 'pairDevice':
              return (methodCall.arguments
                      as Map<Object?, Object?>)['macAddress'] ==
                  '11:22:33:44:55:66';
            case 'disconnect':
              return true;
            case 'isConnected':
              return true;
            case 'printText':
              return (methodCall.arguments as Map<Object?, Object?>)['text'] ==
                  'TEST';
            case 'printBytes':
              final bytes =
                  (methodCall.arguments as Map<Object?, Object?>)['bytes']
                      as Uint8List;
              return bytes.isNotEmpty;
            default:
              return false;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('connect forwards method channel call', () async {
    expect(await platform.connect('AA:BB:CC:DD:EE:FF'), isTrue);
  });

  test('getBondedDevices maps method channel response', () async {
    final devices = await platform.getBondedDevices();

    expect(devices, hasLength(1));
    expect(devices.single, isA<ThermalPrinterDevice>());
    expect(devices.single.name, 'Demo Printer');
    expect(devices.single.macAddress, 'AA:BB:CC:DD:EE:FF');
    expect(devices.single.isBonded, isTrue);
  });

  test('scan and pair methods forward method channel calls', () async {
    final devices = await platform.scanDevices(timeoutSeconds: 5);
    expect(devices, hasLength(1));
    expect(devices.single.isBonded, isFalse);
    expect(await platform.pairDevice('11:22:33:44:55:66'), isTrue);
  });

  test('print commands forward method channel calls', () async {
    expect(await platform.isConnected(), isTrue);
    expect(await platform.printText('TEST'), isTrue);
    expect(await platform.printBytes(Uint8List.fromList([0x1B, 0x40])), isTrue);
    expect(await platform.disconnect(), isTrue);
  });
}
