import 'dart:io';

import 'package:flutter/material.dart';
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
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final ThermalPrinterPlugin _printer = ThermalPrinterPlugin();
  final TextEditingController _textController = TextEditingController(
    text: 'TEST FISI',
  );

  List<ThermalPrinterDevice> _devices = const <ThermalPrinterDevice>[];
  String? _selectedMac;
  String _status = 'Hazir';
  bool _busy = false;
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    _loadBonded();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<bool> _ensurePermissions({bool forScan = false}) async {
    if (!Platform.isAndroid) {
      return true;
    }

    // Some vendor ROMs still gate Bluetooth discovery behind location access.
    final bool needsLocationForScan = forScan;

    final List<Permission> requested = <Permission>[
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      if (needsLocationForScan) Permission.locationWhenInUse,
    ];

    final bool permanentlyDeniedBeforeRequest =
        (await Permission.bluetoothConnect.status).isPermanentlyDenied ||
        (await Permission.bluetoothScan.status).isPermanentlyDenied ||
        (needsLocationForScan &&
            (await Permission.locationWhenInUse.status).isPermanentlyDenied);
    if (permanentlyDeniedBeforeRequest) {
      await openAppSettings();
      return false;
    }

    final Map<Permission, PermissionStatus> statuses = await requested
        .request();
    final bool connectGranted =
        (statuses[Permission.bluetoothConnect] ?? PermissionStatus.denied)
            .isGranted;
    final bool scanGranted =
        (statuses[Permission.bluetoothScan] ?? PermissionStatus.denied)
            .isGranted;
    final bool locationGranted =
        !needsLocationForScan ||
        (statuses[Permission.locationWhenInUse] ?? PermissionStatus.granted)
            .isGranted;

    final bool permanentlyDeniedAfterRequest =
        (statuses[Permission.bluetoothConnect] ?? PermissionStatus.denied)
            .isPermanentlyDenied ||
        (statuses[Permission.bluetoothScan] ?? PermissionStatus.denied)
            .isPermanentlyDenied ||
        (needsLocationForScan &&
            (statuses[Permission.locationWhenInUse] ?? PermissionStatus.denied)
                .isPermanentlyDenied);
    if (permanentlyDeniedAfterRequest) {
      await openAppSettings();
      return false;
    }

    return connectGranted && scanGranted && locationGranted;
  }

  Future<void> _withBusy(Future<void> Function() action) async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
    });
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _loadBonded() async {
    await _withBusy(() async {
      final bool ok = await _ensurePermissions();
      if (!ok) {
        setState(() {
          _status = 'Bluetooth izinleri gerekli';
        });
        return;
      }

      final List<ThermalPrinterDevice> devices = await _printer
          .getBondedDevices();
      if (!mounted) {
        return;
      }

      setState(() {
        _devices = devices;
        _selectedMac = devices.isEmpty ? null : devices.first.macAddress;
        _status = devices.isEmpty
            ? 'Eslestirilmis yazici yok'
            : '${devices.length} eslesmis yazici var';
      });
    });
  }

  Future<void> _scanNearby() async {
    final bool ok = await _ensurePermissions(forScan: true);
    if (!ok) {
      if (mounted) {
        setState(() {
          _status = 'Tarama icin izin gerekli';
        });
      }
      return;
    }

    if (!mounted) {
      return;
    }

    final NavigatorState? navigator = _navigatorKey.currentState;
    if (navigator == null) {
      return;
    }

    final ThermalPrinterDevice? selected = await navigator.push(
      MaterialPageRoute<ThermalPrinterDevice>(
        builder: (BuildContext context) => _ScanPrinterPage(printer: _printer),
      ),
    );

    if (!mounted || selected == null) {
      return;
    }

    setState(() {
      final Map<String, ThermalPrinterDevice> merged =
          <String, ThermalPrinterDevice>{
            for (final ThermalPrinterDevice device in _devices)
              device.macAddress: device,
            selected.macAddress: selected,
          };
      _devices = merged.values.toList(growable: false);
      _selectedMac = selected.macAddress;
      _status = '${selected.name} secildi';
    });
  }

  Future<void> _connect() async {
    if (_selectedMac == null) {
      setState(() {
        _status = 'Listeden cihaz secin';
      });
      return;
    }

    await _withBusy(() async {
      final bool ok = await _ensurePermissions();
      if (!ok) {
        setState(() {
          _status = 'Bluetooth izinleri gerekli';
        });
        return;
      }

      final ThermalPrinterDevice selected = _devices.firstWhere(
        (ThermalPrinterDevice e) => e.macAddress == _selectedMac,
      );

      final bool connected = await _printer.connect(selected.macAddress);

      final bool isConnected = await _printer.isConnected();
      if (!mounted) {
        return;
      }
      setState(() {
        _connected = connected && isConnected;
        _status = _connected
            ? 'Yazici baglandi'
            : 'Baglanti basarisiz. Gerekirse bir kez sistem Bluetooth ayarindan eslestirin.';
      });

      // Refresh bonded list after a successful connection so later connects are faster.
      if (_connected) {
        final List<ThermalPrinterDevice> bonded = await _printer
            .getBondedDevices();
        if (!mounted) {
          return;
        }
        setState(() {
          final Map<String, ThermalPrinterDevice> merged =
              <String, ThermalPrinterDevice>{
                for (final ThermalPrinterDevice device in _devices)
                  device.macAddress: device,
                for (final ThermalPrinterDevice device in bonded)
                  device.macAddress: device,
              };
          _devices = merged.values.toList(growable: false);
        });
      }
    });
  }

  Future<void> _printText() async {
    await _withBusy(() async {
      final bool printed = await _printer.printText(_textController.text);
      if (!mounted) {
        return;
      }
      setState(() {
        _status = printed ? 'Cikti gonderildi' : 'Cikti gonderilemedi';
      });
    });
  }

  Future<void> _disconnect() async {
    await _withBusy(() async {
      await _printer.disconnect();
      if (!mounted) {
        return;
      }
      setState(() {
        _connected = false;
        _status = 'Baglanti kapatildi';
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      home: Scaffold(
        appBar: AppBar(title: const Text('Host App Printer Test')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton(
                    onPressed: _busy ? null : _loadBonded,
                    child: const Text('Load Paired'),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : _scanNearby,
                    child: const Text('Scan Nearby'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedMac,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Printers'),
                items: _devices
                    .map(
                      (ThermalPrinterDevice d) => DropdownMenuItem<String>(
                        value: d.macAddress,
                        child: Text(
                          '${d.name} (${d.macAddress}) ${d.isBonded ? '[paired]' : '[not paired]'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _busy
                    ? null
                    : (String? value) {
                        setState(() {
                          _selectedMac = value;
                        });
                      },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _textController,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Print text'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _connect,
                child: const Text('Connect'),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: _busy || !_connected ? null : _printText,
                child: const Text('Print Text'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy || !_connected ? null : _disconnect,
                child: const Text('Disconnect'),
              ),
              const SizedBox(height: 20),
              Text('Connected: ${_connected ? 'yes' : 'no'}'),
              const SizedBox(height: 8),
              Text('Status: $_status'),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanPrinterPage extends StatefulWidget {
  const _ScanPrinterPage({required this.printer});

  final ThermalPrinterPlugin printer;

  @override
  State<_ScanPrinterPage> createState() => _ScanPrinterPageState();
}

class _ScanPrinterPageState extends State<_ScanPrinterPage> {
  List<ThermalPrinterDevice> _devices = const <ThermalPrinterDevice>[];
  bool _running = false;
  bool _scanInProgress = false;
  String _status = 'Tarama basliyor...';

  @override
  void initState() {
    super.initState();
    _startLoop();
  }

  @override
  void dispose() {
    _running = false;
    super.dispose();
  }

  Future<void> _startLoop() async {
    if (_running) {
      return;
    }
    _running = true;

    while (_running && mounted) {
      setState(() {
        _scanInProgress = true;
        _status = 'Taraniyor...';
      });

      List<ThermalPrinterDevice> scanned = const <ThermalPrinterDevice>[];
      try {
        scanned = await widget.printer.scanDevices(timeoutSeconds: 4);
      } catch (error) {
        if (!mounted) {
          return;
        }
        setState(() {
          _scanInProgress = false;
          _status = 'Hata: $error';
        });
        await Future<void>.delayed(const Duration(seconds: 1));
        continue;
      }

      if (!_running || !mounted) {
        return;
      }

      setState(() {
        final Map<String, ThermalPrinterDevice> merged =
            <String, ThermalPrinterDevice>{
              for (final ThermalPrinterDevice device in _devices)
                device.macAddress: device,
              for (final ThermalPrinterDevice device in scanned)
                device.macAddress: device,
            };
        _devices = merged.values.toList(growable: false);
        _scanInProgress = false;
        _status = _devices.isEmpty
            ? 'Henuz cihaz yok. Yaziciyi pairing moduna alin.'
            : '${_devices.length} cihaz bulundu';
      });

      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  void _selectDevice(ThermalPrinterDevice device) {
    _running = false;
    Navigator.of(context).pop(device);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Yazici Tara'),
        actions: <Widget>[
          IconButton(
            onPressed: _scanInProgress
                ? null
                : () {
                    if (!_running) {
                      _startLoop();
                    }
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          LinearProgressIndicator(
            minHeight: 3,
            value: _scanInProgress ? null : 1,
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Align(alignment: Alignment.centerLeft, child: Text(_status)),
          ),
          Expanded(
            child: _devices.isEmpty
                ? const Center(child: Text('Bulunan cihaz burada listelenecek'))
                : ListView.separated(
                    itemCount: _devices.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) {
                      final ThermalPrinterDevice device = _devices[index];
                      return ListTile(
                        title: Text(device.name),
                        subtitle: Text(device.macAddress),
                        trailing: Text(
                          device.isBonded ? 'paired' : 'not paired',
                        ),
                        onTap: () => _selectDevice(device),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
