import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:thermal_printer_plugin/thermal_printer_plugin.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _thermalPrinterPlugin = ThermalPrinterPlugin();
  final _messageController = TextEditingController(text: 'TEST FISI');

  List<ThermalPrinterDevice> _availablePrinters = const [];
  String? _selectedMacAddress;
  String _status = 'Hazir';
  bool _busy = false;
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshConnectionState());
    unawaited(_loadBondedPrinters());
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _refreshConnectionState() async {
    final connected = await _thermalPrinterPlugin.isConnected();
    if (!mounted) {
      return;
    }

    setState(() {
      _connected = connected;
    });
  }

  Future<void> _loadBondedPrinters() async {
    final hasPermission = await _ensureBluetoothPermission(force: true);
    if (!hasPermission) {
      return;
    }

    if (_busy) {
      return;
    }

    setState(() {
      _busy = true;
      _status = 'Eslestirilmis yazicilar yukleniyor...';
    });

    try {
      final devices = await _thermalPrinterPlugin.getBondedDevices();
      if (!mounted) {
        return;
      }

      setState(() {
        _availablePrinters = devices;
        _selectedMacAddress =
            devices.any((device) => device.macAddress == _selectedMacAddress)
            ? _selectedMacAddress
            : devices.isNotEmpty
            ? devices.first.macAddress
            : null;
        _status = devices.isEmpty
            ? 'Eslestirilmis yazici bulunamadi'
            : '${devices.length} eslestirilmis yazici bulundu';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _status = 'Hata: $error';
      });
    } finally {
      if (!mounted) {
        return;
      }

      setState(() {
        _busy = false;
      });
    }
  }

  Future<void> _scanPrinters() async {
    final hasPermission = await _ensureBluetoothPermission(
      force: true,
      forScan: true,
    );
    if (!hasPermission) {
      return;
    }

    if (_busy) {
      return;
    }

    setState(() {
      _busy = true;
      _status = 'Yazicilar taraniyor...';
    });

    try {
      final scanned = await _thermalPrinterPlugin.scanDevices(
        timeoutSeconds: 18,
      );
      if (!mounted) {
        return;
      }

      setState(() {
        _availablePrinters = scanned;
        _selectedMacAddress =
            scanned.any((device) => device.macAddress == _selectedMacAddress)
            ? _selectedMacAddress
            : scanned.isNotEmpty
            ? scanned.first.macAddress
            : null;
        _status = scanned.isEmpty
            ? 'Taramada cihaz bulunamadi. Yaziciyi pair/discoverable moda alin ve tekrar deneyin.'
            : '${scanned.length} cihaz bulundu';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _status = 'Hata: $error';
      });
    } finally {
      if (!mounted) {
        return;
      }

      setState(() {
        _busy = false;
      });
    }
  }

  Future<bool> _ensureBluetoothPermission({
    bool force = false,
    bool forScan = false,
  }) async {
    if (!Platform.isAndroid) {
      return true;
    }

    final requiresLegacyLocation = _requiresLocationForScan();

    var connectStatus = await Permission.bluetoothConnect.status;
    var scanStatus = await Permission.bluetoothScan.status;
    var locationStatus = await Permission.locationWhenInUse.status;

    if (!connectStatus.isGranted ||
        !scanStatus.isGranted ||
        (forScan && requiresLegacyLocation && !locationStatus.isGranted)) {
      final permissions = <Permission>[
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
      ];
      if (forScan && requiresLegacyLocation) {
        permissions.add(Permission.locationWhenInUse);
      }

      final statuses = await permissions.request();
      connectStatus = statuses[Permission.bluetoothConnect] ?? connectStatus;
      scanStatus = statuses[Permission.bluetoothScan] ?? scanStatus;
      locationStatus = statuses[Permission.locationWhenInUse] ?? locationStatus;
    }

    final locationOk =
        !forScan || !requiresLegacyLocation || locationStatus.isGranted;
    if (connectStatus.isGranted && scanStatus.isGranted && locationOk) {
      return true;
    }

    if (force) {
      final grantedAfterDialog = await _showPermissionDialogAndRetry();
      if (grantedAfterDialog) {
        return true;
      }
    }

    if (connectStatus.isPermanentlyDenied ||
        scanStatus.isPermanentlyDenied ||
        (forScan &&
            requiresLegacyLocation &&
            locationStatus.isPermanentlyDenied)) {
      await openAppSettings();
    }

    if (!mounted) {
      return false;
    }

    setState(() {
      _status = 'Bluetooth izni gerekli';
    });
    return false;
  }

  bool _requiresLocationForScan() {
    final sdk = _extractAndroidSdkInt();
    return sdk != null && sdk <= 30;
  }

  int? _extractAndroidSdkInt() {
    final match = RegExp(
      r'SDK\s*(\d+)',
    ).firstMatch(Platform.operatingSystemVersion);
    if (match == null) {
      return null;
    }
    return int.tryParse(match.group(1) ?? '');
  }

  Future<bool> _showPermissionDialogAndRetry() async {
    if (!mounted) {
      return false;
    }

    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Bluetooth izni gerekli'),
          content: const Text(
            'Yazici listesi ve baglanti icin Bluetooth iznini vermeniz gerekiyor.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop('retry');
              },
              child: const Text('Tekrar Dene'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop('settings');
              },
              child: const Text('Ayarlara Git'),
            ),
          ],
        );
      },
    );

    if (action == 'retry') {
      final statuses = await [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
        if (_requiresLocationForScan()) Permission.locationWhenInUse,
      ].request();
      final connectGranted =
          statuses[Permission.bluetoothConnect]?.isGranted ?? false;
      final scanGranted =
          statuses[Permission.bluetoothScan]?.isGranted ?? false;
      final locationGranted =
          !_requiresLocationForScan() ||
          (statuses[Permission.locationWhenInUse]?.isGranted ?? false);
      return connectGranted && scanGranted && locationGranted;
    }

    if (action == 'settings') {
      await openAppSettings();
      final connectStatus = await Permission.bluetoothConnect.status;
      final scanStatus = await Permission.bluetoothScan.status;
      final locationStatus = await Permission.locationWhenInUse.status;
      final locationGranted =
          !_requiresLocationForScan() || locationStatus.isGranted;
      return connectStatus.isGranted && scanStatus.isGranted && locationGranted;
    }

    return false;
  }

  Future<void> _runAction(
    Future<bool> Function() action,
    String successMessage,
  ) async {
    if (_busy) {
      return;
    }

    setState(() {
      _busy = true;
      _status = 'Islem suruyor...';
    });

    try {
      final ok = await action();
      if (!mounted) {
        return;
      }

      setState(() {
        _status = ok ? successMessage : 'Islem basarisiz';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _status = 'Hata: $error';
      });
    } finally {
      if (!mounted) {
        return;
      }

      await _refreshConnectionState();
      setState(() {
        _busy = false;
      });
    }
  }

  Future<void> _connect() async {
    final hasPermission = await _ensureBluetoothPermission(force: true);
    if (!hasPermission) {
      return;
    }

    final macAddress = _selectedMacAddress;
    if (macAddress == null) {
      setState(() {
        _status = 'Once listeden bir yazici secin';
      });
      return;
    }

    ThermalPrinterDevice? selected;
    for (final device in _availablePrinters) {
      if (device.macAddress == macAddress) {
        selected = device;
        break;
      }
    }

    if (selected != null && !selected.isBonded) {
      final paired = await _runPairFlow(macAddress, selected.name);
      if (!paired) {
        return;
      }
    }

    await _runAction(() async {
      try {
        return await _thermalPrinterPlugin.connect(macAddress);
      } on PlatformException catch (error) {
        final permissionError =
            error.code == 'PERMISSION_DENIED' ||
            (error.message?.toLowerCase().contains('permission') ?? false);
        if (!permissionError) {
          rethrow;
        }

        final granted = await _ensureBluetoothPermission(force: true);
        if (!granted) {
          return false;
        }

        return _thermalPrinterPlugin.connect(macAddress);
      }
    }, 'Yazici baglandi');
  }

  Future<bool> _runPairFlow(String macAddress, String name) async {
    final hasPermission = await _ensureBluetoothPermission(force: true);
    if (!hasPermission) {
      return false;
    }

    if (_busy) {
      return false;
    }

    setState(() {
      _busy = true;
      _status = '$name eslestiriliyor...';
    });

    try {
      final paired = await _thermalPrinterPlugin.pairDevice(macAddress);
      if (!mounted) {
        return false;
      }

      setState(() {
        _status = paired ? 'Eslestirme tamamlandi' : 'Eslestirme basarisiz';
      });

      if (paired) {
        final refreshed = await _thermalPrinterPlugin.getBondedDevices();
        if (!mounted) {
          return false;
        }

        setState(() {
          final merged = <String, ThermalPrinterDevice>{
            for (final item in _availablePrinters) item.macAddress: item,
            for (final item in refreshed) item.macAddress: item,
          };
          _availablePrinters = merged.values.toList(growable: false);
        });
      }

      return paired;
    } catch (error) {
      if (!mounted) {
        return false;
      }

      setState(() {
        _status = 'Hata: $error';
      });
      return false;
    } finally {
      if (!mounted) {
        return false;
      }

      setState(() {
        _busy = false;
      });
    }
  }

  Future<void> _print() async {
    await _runAction(
      () => _thermalPrinterPlugin.printText(_messageController.text),
      'Metin gonderildi',
    );
  }

  Future<void> _disconnect() async {
    await _runAction(_thermalPrinterPlugin.disconnect, 'Baglanti kapatildi');
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE46A25)),
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text('Thermal Printer Demo')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedMacAddress,
                      decoration: const InputDecoration(
                        labelText: 'Discovered printers',
                      ),
                      items: _availablePrinters
                          .map(
                            (device) => DropdownMenuItem<String>(
                              value: device.macAddress,
                              child: Text(
                                '${device.name} (${device.macAddress}) ${device.isBonded ? '[paired]' : '[not paired]'}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: _busy
                          ? null
                          : (value) {
                              setState(() {
                                _selectedMacAddress = value;
                              });
                            },
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filledTonal(
                    onPressed: _busy ? null : _scanPrinters,
                    tooltip: 'Scan nearby printers',
                    icon: const Icon(Icons.radar),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _loadBondedPrinters,
                    icon: const Icon(Icons.link),
                    label: const Text('Load Paired'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _scanPrinters,
                    icon: const Icon(Icons.search),
                    label: const Text('Scan Nearby'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_selectedMacAddress != null)
                Text('Selected MAC: $_selectedMacAddress'),
              if (_availablePrinters.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Scan Nearby sadece discoverable (pairing modundaki) Bluetooth Classic cihazlari bulur. Yaziciyi pairing/discoverable moda alip tekrar tarayin.',
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _messageController,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Print text'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy || _selectedMacAddress == null
                    ? null
                    : _connect,
                child: const Text('Connect'),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: _busy || !_connected ? null : _print,
                child: const Text('Print Text'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy || !_connected ? null : _disconnect,
                child: const Text('Disconnect'),
              ),
              const SizedBox(height: 24),
              Text('Connected: ${_connected ? 'yes' : 'no'}'),
              const SizedBox(height: 8),
              Text('Status: $_status'),
              const SizedBox(height: 12),
              const Text(
                'Android tarafinda cihaz once eslestirilmis olmali. Android 12+ icin uygulama ilk baglanti oncesi Bluetooth izni ister.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
