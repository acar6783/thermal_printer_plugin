class ThermalPrinterDevice {
  const ThermalPrinterDevice({
    required this.name,
    required this.macAddress,
    required this.isBonded,
  });

  final String name;
  final String macAddress;
  final bool isBonded;

  factory ThermalPrinterDevice.fromMap(Map<Object?, Object?> map) {
    return ThermalPrinterDevice(
      name: (map['name'] as String?)?.trim().isNotEmpty == true
          ? map['name'] as String
          : 'Unknown printer',
      macAddress: map['macAddress'] as String? ?? '',
      isBonded: map['isBonded'] == true,
    );
  }
}
