import 'dart:math' as math;

// 语言包模型
class DownloadBasePack {
  final String code;
  final String name;
  final String version;
  final String uId;
  final bool isDefault;
  bool isDownloaded;
  String? localVersion; // 本地版本

  DownloadBasePack({
    required this.code,
    required this.name,
    required this.version,
    required this.uId,
    this.isDefault = false,
    this.isDownloaded = false,
    this.localVersion,
  });

  DownloadBasePack copyWith({
    String? code,
    String? name,
    String? version,
    String? uId,
    bool? isDefault,
    bool? isDownloaded,
    String? localVersion,
  }) {
    return DownloadBasePack(
      code: code ?? this.code,
      name: name ?? this.name,
      version: version ?? this.version,
      uId: uId ?? this.uId,
      isDefault: isDefault ?? this.isDefault,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      localVersion: localVersion ?? this.localVersion,
    );
  }

  // 是否需要更新
  bool get needsUpdate {
    if (!isDownloaded || localVersion == null) return false;
    return compareVersions(version, localVersion!) > 0;
  }

  // 版本比较函数
  static int compareVersions(String version1, String version2) {
    return version1.compareTo(version2);
  }

  factory DownloadBasePack.fromJson(Map<String, dynamic> json) {
    return DownloadBasePack(
      code: json['Code'] ?? '',
      name: json['Name'] ?? '',
      version: json['Version'] ?? '',
      uId: json['UId'] ?? '',
      //id: json['Id'] ?? 0,
      //createDateTime: json['CreateDateTime'] ?? '',
      //isDeleted: json['IsDeleted'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'name': name,
      'version': version,
      'uId': uId,
      'isDefault': isDefault,
      'isDownloaded': isDownloaded,
      'localVersion': localVersion,
    };
  }
}

class ConfigPack extends DownloadBasePack {
  ConfigPack({
    required super.code,
    required super.name,
    required super.version,
    required super.uId,
  });

  factory ConfigPack.fromJson(Map<String, dynamic> json) => ConfigPack(
    code: json['code'] ?? "0.0.1",
    name: json['name'] ?? "0.0.1",
    version: json['version'] ?? "0.0.1",
    uId: json['uId'] ?? "0.0.1",
  );
}

class LanguagePack extends DownloadBasePack {
  LanguagePack({
    required super.code,
    required super.name,
    required super.version,
    required super.uId,
  });

  factory LanguagePack.fromJson(Map<String, dynamic> json) => LanguagePack(
    code: json['code'] ?? "0.0.1",
    name: json['name'] ?? "0.0.1",
    version: json['version'] ?? "0.0.1",
    uId: json['uId'] ?? "0.0.1",
  );
}
