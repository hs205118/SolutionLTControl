import 'dart:math' as math;

// 语言包模型
class LanguagePack {
  final String code;
  final String name;
  final String version;
  final String uId;
  final bool isDefault;
  bool isDownloaded;
  String? localVersion; // 本地版本

  LanguagePack({
    required this.code,
    required this.name,
    required this.version,
    required this.uId,
    this.isDefault = false,
    this.isDownloaded = false,
    this.localVersion,
  });

  // 是否需要更新
  bool get needsUpdate {
    if (!isDownloaded || localVersion == null) return false;
    return compareVersions(version, localVersion!) > 0;
  }

  // 版本比较函数
  static int compareVersions(String version1, String version2) {
    List<int> v1 = version1
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
    List<int> v2 = version2
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();

    int maxLength = math.max(v1.length, v2.length);

    for (int i = 0; i < maxLength; i++) {
      int val1 = i < v1.length ? v1[i] : 0;
      int val2 = i < v2.length ? v2[i] : 0;

      if (val1 > val2) return 1;
      if (val1 < val2) return -1;
    }
    return 0;
  }

  factory LanguagePack.fromJson(Map<String, dynamic> json) {
    return LanguagePack(
      code: json['Code'] ?? '',
      name: json['Name'] ?? '',
      version: json['Version'] ?? '',
      uId: json['UId'] ?? '',
      isDefault: json['IsDefault'] ?? false,
      isDownloaded: json['IsDownloaded'] ?? false,
      localVersion: json['LocalVersion'] ?? '',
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
