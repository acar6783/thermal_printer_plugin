# thermal_printer_plugin

A Flutter plugin for Android Bluetooth Classic thermal printers. The plugin keeps connection handling on the Kotlin side and exposes a small Flutter API for connect, disconnect and print operations.

## Supported flow

- Scan nearby Bluetooth devices from the app
- Pair a discovered device from the app when needed
- List already paired Bluetooth printers
- Connect to a printer with its MAC address
- Keep the socket open across multiple print calls
- Print plain text or raw ESC/POS bytes
- Disconnect explicitly when the session ends

## Dart API

```dart
import 'dart:typed_data';
import 'package:thermal_printer_plugin/thermal_printer_plugin.dart';

final printer = ThermalPrinterPlugin();

final discovered = await printer.scanDevices(timeoutSeconds: 6);
final target = discovered.first;

if (!target.isBonded) {
	await printer.pairDevice(target.macAddress);
}

await printer.connect(target.macAddress);
await printer.printText('TEST FISI');
await printer.printBytes(Uint8List.fromList([0x1B, 0x40]));
await printer.disconnect();
```

## Android permissions

The plugin manifest declares the Bluetooth permissions required for Android 12+ and legacy Android versions. Your app still needs to request `BLUETOOTH_CONNECT` at runtime before calling `connect`.
For discovery on some vendor ROMs, requesting location permission at runtime can still be required.

## Implementation notes

- Bluetooth work runs on a single background executor to avoid overlapping writes.
- The plugin keeps a single `BluetoothSocket` and `OutputStream` alive until `disconnect`.
- Raw bytes are written in 512-byte chunks with a short delay between chunks for better stability on common ESC/POS devices.

## Next steps

- Add ESC/POS helpers on the Dart side and send bytes with `printBytes`
- Add a serialized print queue and bounded reconnect retry logic if you need unattended printing

