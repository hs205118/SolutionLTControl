import 'download_base_provider.dart';
import 'download_base_pack.dart';

import 'dart:ui' as ui;

// 配置包提供者
class ConfigProvider extends DownloadBaseProvider<ConfigPack> {
  @override
  ConfigPack createPackage(data) {
    return new ConfigPack(
      code: data['Name'],
      name: data['Name'],
      version: data['Name'],
      uId: data['Name'],
    );
  }

  @override
  String get verifyTag => 'LTConfig';

  @override
  String get assetsPath => 'assets/config';

  @override
  String get apiEndpointGetPacket => '/api/languages/getLanguaes';

  @override
  String get apiEndpointDownloadPacket => '/api/languages/download';

  @override
  ConfigPack createPackageFromJson(Map<String, dynamic> json) {
    // TODO: implement createPackageFromJson
    throw UnimplementedError();
  }
}
