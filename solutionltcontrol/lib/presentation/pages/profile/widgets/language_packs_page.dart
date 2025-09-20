import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'login_page.dart';
import '../../../config/language_provider.dart';
import '../../../config/user_provider.dart';
import '../../../config/theme_provider.dart';
import '../../../config/app_theme.dart';
import '../../../config/app_theme.dart';

// 语言包下载页面
class LanguagePacksPage extends StatefulWidget {
  final LanguageProvider languageProvider;

  const LanguagePacksPage({Key? key, required this.languageProvider})
    : super(key: key);

  @override
  _LanguagePacksPageState createState() => _LanguagePacksPageState();
}

class _LanguagePacksPageState extends State<LanguagePacksPage> {
  bool _isLoading = false;
  bool _isInitialized = false;
  Map<String, double> _downloadProgress = {}; // 下载进度映射
  Set<String> _downloadingPacks = {}; // 正在下载的语言包

  @override
  void initState() {
    super.initState();
    _fetchLanguagePacks();
  }

  Future<void> _fetchLanguagePacks() async {
    setState(() {
      _isLoading = true;
    });

    await widget.languageProvider.fetchAvailableLanguages();

    setState(() {
      _isLoading = false;
      _isInitialized = true;
    });
  }

  Future<void> _downloadLanguagePack(LanguagePack pack) async {
    setState(() {
      _downloadingPacks.add(pack.code);
      _downloadProgress[pack.code] = 0.0;
    });

    // 模拟下载进度
    for (int i = 0; i <= 100; i += 10) {
      await Future.delayed(Duration(milliseconds: 100));
      if (mounted) {
        setState(() {
          _downloadProgress[pack.code] = i / 100.0;
        });
      }
    }

    // 实际下载
    bool success = await widget.languageProvider.downloadLanguagePack(pack);

    setState(() {
      _downloadingPacks.remove(pack.code);
      _downloadProgress.remove(pack.code);
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? widget.languageProvider.translate('download_success')
                : widget.languageProvider.translate('download_failed'),
          ),
          backgroundColor: success ? Colors.green : Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.languageProvider.translate('download_language_pack'),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _isLoading ? null : _fetchLanguagePacks,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading && !_isInitialized) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(widget.languageProvider.translate('loading')),
          ],
        ),
      );
    }

    final availableLanguages = widget.languageProvider.availableLanguages;

    if (availableLanguages.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.language, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              widget.languageProvider.translate('no_available_languages') ??
                  '暂无可下载的语言包',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            SizedBox(height: 8),
            Text(
              widget.languageProvider.translate('all_languages_downloaded') ??
                  '所有语言包都已下载',
              style: TextStyle(color: Colors.grey[600]),
            ),
            SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _fetchLanguagePacks,
              icon: Icon(Icons.refresh),
              label: Text(widget.languageProvider.translate('refresh')),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // 顶部提示信息
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(16),
          color: Theme.of(context).primaryColor.withOpacity(0.1),
          child: Text(
            widget.languageProvider.translate('language_pack_description') ??
                '选择要下载的语言包，下载后即可在语言设置中切换使用。',
            style: TextStyle(color: Theme.of(context).primaryColor),
          ),
        ),
        // 语言包列表
        Expanded(
          child: ListView.separated(
            padding: EdgeInsets.all(16),
            itemCount: availableLanguages.length,
            separatorBuilder: (context, index) => SizedBox(height: 8),
            itemBuilder: (context, index) {
              final pack = availableLanguages[index];
              final isDownloading = _downloadingPacks.contains(pack.code);
              final progress = _downloadProgress[pack.code] ?? 0.0;

              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      pack.code.split('_')[0].toUpperCase(),
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(pack.name),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${pack.code} ${pack.version ?? ''}'),
                      if (isDownloading) ...[
                        SizedBox(height: 8),
                        LinearProgressIndicator(value: progress),
                        SizedBox(height: 4),
                        Text(
                          '${widget.languageProvider.translate('downloading')} ${(progress * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ],
                  ),
                  trailing: isDownloading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : IconButton(
                          icon: Icon(Icons.download),
                          onPressed: () => _downloadLanguagePack(pack),
                        ),
                  onTap: isDownloading
                      ? null
                      : () => _downloadLanguagePack(pack),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
