class UnitConfig {
  final int unitCode;
  final String unitName;
  final String material;

  UnitConfig({
    required this.unitCode,
    required this.unitName,
    required this.material,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnitConfig &&
          runtimeType == other.runtimeType &&
          unitCode == other.unitCode &&
          unitName == other.unitName &&
          material == other.material;

  @override
  int get hashCode => Object.hash(unitCode, unitName, material);

  factory UnitConfig.fromJson(Map<String, dynamic> json) => UnitConfig(
        unitCode: json['Code'] as int? ?? 0,
        unitName: json['Name'] as String? ?? "",
        material: json['Material'] as String? ?? "",
      );

  Map<String, dynamic> toJson() => {
        'Code': unitCode,
        'Name': unitName,
        'Material': material,
      };
}

class DeviceConfig {
  final int deviceCode;
  final String deviceName;
  final List<UnitConfig> listUnit;

  DeviceConfig({
    required this.deviceCode,
    required this.deviceName,
    required this.listUnit,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceConfig &&
          runtimeType == other.runtimeType &&
          deviceCode == other.deviceCode &&
          deviceName == other.deviceName &&
          _listEquals(listUnit, other.listUnit);

  @override
  int get hashCode =>
      Object.hash(deviceCode, deviceName, Object.hashAll(listUnit));

  bool _listEquals(List<UnitConfig> a, List<UnitConfig> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  factory DeviceConfig.fromJson(Map<String, dynamic> json) => DeviceConfig(
        deviceCode: json['Code'] as int? ?? 0,
        deviceName: json['DevName'] as String? ?? "",
        listUnit: (json['UnitLst'] as List? ?? [])
            .map((e) => UnitConfig.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'Code': deviceCode,
        'DevName': deviceName,
        'UnitLst': listUnit.map((e) => e.toJson()).toList(),
      };
}

class SettingsConfig {
  final String version;
  final List<DeviceConfig> deviceList;

  SettingsConfig({required this.deviceList, required this.version});

  factory SettingsConfig.fromJson(Map<String, dynamic> json) => SettingsConfig(
        version: json['Version'] ?? "0.0.1",
        deviceList: (json['ListDevices'] as List? ?? [])
            .map((e) => DeviceConfig.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'Version': version,
        'ListDevices': deviceList.map((e) => e.toJson()).toList(),
      };

  SettingsConfig copyWith({
    String? urlServer,
    String? version,
    List<DeviceConfig>? deviceList,
    String? language,
    int? themeIndex,
  }) {
    return SettingsConfig(
      version: version ?? this.version,
      deviceList: deviceList ?? this.deviceList,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SettingsConfig &&
          runtimeType == other.runtimeType &&
          version == other.version &&
          _listEquals(deviceList, other.deviceList);

  bool _listEquals(List<DeviceConfig> a, List<DeviceConfig> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(version, Object.hashAll(deviceList));
}
