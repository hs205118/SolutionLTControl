// 语言包模型
class DownloadBasePack {
  final String code;
  final String name;
  final String version;
  final String uId;

  ///对于从服务器拿到的数据包要与本地对比，所以加一个字段记录本地的版本
  ///用于显示到界面
  String localVersion = '';

  //如果去读取数据时候需要这个路径
  late String filePath = '';

  ///是否是内置目录下的文件
  bool isInternFile = true;

  DownloadBasePack({
    required this.code,
    required this.name,
    required this.version,
    required this.uId,
  });

  DownloadBasePack copyWith({
    String? code,
    String? name,
    String? version,
    String? uId,
    String? localVersion,
  }) {
    return DownloadBasePack(
      code: code ?? this.code,
      name: name ?? this.name,
      version: version ?? this.version,
      uId: uId ?? this.uId,
    );
  }

  ///更新本地的版本用于显示到界面
  void updateLocalVersion(String localVersion) {
    this.localVersion = localVersion;
  }

  void setFilePath(String curFilePath) {
    filePath = curFilePath;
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
    );
  }

  Map<String, dynamic> toJson() {
    return {'code': code, 'name': name, 'version': version, 'uId': uId};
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
        code: json['Code'] ?? "",
        name: json['Name'] ?? "",
        version: json['Version'] ?? "",
        uId: json['UId'] ?? "",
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
        code: json['Code'] ?? "",
        name: json['Name'] ?? "",
        version: json['Version'] ?? "",
        uId: json['UId'] ?? "",
      );
}
