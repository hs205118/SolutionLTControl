import 'download_base_provider.dart';
import 'download_base_pack.dart';

import 'dart:ui' as ui;

// 配置包提供者
class LanguageProvider extends DownloadBaseProvider<LanguagePack> {
  @override
  LanguagePack createPackage(data) {
    return new LanguagePack(
      code: data['Name'],
      name: data['Name'],
      version: data['Name'],
      uId: data['Name'],
    );
  }

  @override
  LanguagePack createPackageFromJson(Map<String, dynamic> json) {
    return LanguagePack.fromJson(json);
  }

  @override
  String get verifyTag => 'Language';

  @override
  String get assetsPath => 'assets/languages';

  @override
  String get apiEndpointGetPacket => '/api/languages/getLanguaes';

  @override
  String get apiEndpointDownloadPacket => '/api/languages/download';

  String translate(String key) {
    //return _currentLanguageData[key] ?? key;
    return key;
  }
}
