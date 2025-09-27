import 'package:flutter/material.dart';
import '../../../../config/download_base_pack.dart';
import '../../../../config/language_provider.dart';
import '../../../../config/language_pack.dart';

class UpgradeLanguagePage extends StatefulWidget {
  final LanguageProvider languageProvider;

  const UpgradeLanguagePage({Key? key, required this.languageProvider})
    : super(key: key);

  @override
  _UpgradeLanguagePageState createState() => _UpgradeLanguagePageState();
}

class _UpgradeLanguagePageState extends State<UpgradeLanguagePage> {
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _error;
  Set<String> _downloadingPacks = {};

  @override
  void initState() {
    super.initState();
    _fetchLanguagePacks();
  }

  //请求服务器获取可以更新的数据包
  Future<void> _fetchLanguagePacks() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      await widget.languageProvider.fetchAvailablePackages();
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isInitialized = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isInitialized = true;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _downloadLanguagePack(LanguagePack pack) async {
    if (!mounted) return;

    setState(() {
      _downloadingPacks.add(pack.code);
    });

    bool success = false;
    String message = '';

    try {
      success = await widget.languageProvider.downloadPackage(pack);
      message = success
          ? widget.languageProvider.translate('download_success') ?? '下载成功'
          : widget.languageProvider.translate('download_failed') ?? '下载失败';
    } catch (e) {
      message = '下载失败: ${e.toString()}';
    }

    if (mounted) {
      setState(() {
        _downloadingPacks.remove(pack.code);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: success ? Colors.green : Colors.red,
          action: !success
              ? SnackBarAction(
                  label: '重试',
                  textColor: Colors.white,
                  onPressed: () => _downloadLanguagePack(pack),
                )
              : null,
        ),
      );
    }
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
          SizedBox(height: 16),
          Text('获取语言包失败', style: Theme.of(context).textTheme.titleLarge),
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              _error ?? '网络连接失败',
              style: TextStyle(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _isLoading ? null : _fetchLanguagePacks,
            icon: Icon(Icons.refresh),
            label: Text('重试'),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text(widget.languageProvider.translate('loading') ?? '正在获取语言包...'),
          SizedBox(height: 8),
          Text('请稍候', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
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
                '所有语言包都已是最新版本',
            style: TextStyle(color: Colors.grey[600]),
          ),
          SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _isLoading ? null : _fetchLanguagePacks,
            icon: Icon(Icons.refresh),
            label: Text(widget.languageProvider.translate('refresh') ?? '刷新'),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguagePackItem(LanguagePack pack) {
    final isDownloading = _downloadingPacks.contains(pack.code);
    final isUpdate = pack.needsUpdate;

    return Card(
      margin: EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isUpdate
              ? Colors.orange[100]
              : Theme.of(context).primaryColor.withOpacity(0.1),
          child: isUpdate
              ? Icon(Icons.update, color: Colors.orange[700])
              : Text(
                  pack.code.split('_')[0].toUpperCase(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).primaryColor,
                  ),
                ),
        ),
        title: Row(
          children: [
            Expanded(child: Text(pack.name)),
            if (isUpdate)
              Container(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orange,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '有更新',
                  style: TextStyle(color: Colors.white, fontSize: 10),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('${pack.code}'),
                SizedBox(width: 8),
                Text('v${pack.version}'),
                if (isUpdate && pack.localVersion != null) ...[
                  SizedBox(width: 8),
                  Text(
                    '(当前: v${pack.localVersion})',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ],
              ],
            ),
            if (isDownloading) ...[
              SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Theme.of(context).primaryColor,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    isUpdate ? '正在更新...' : '正在下载...',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).primaryColor,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        trailing: isDownloading
            ? SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Theme.of(context).primaryColor,
                  ),
                ),
              )
            : IconButton(
                icon: Icon(isUpdate ? Icons.update : Icons.download),
                tooltip: isUpdate ? '更新' : '下载',
                onPressed: () => _downloadLanguagePack(pack),
              ),
        onTap: isDownloading ? null : () => _downloadLanguagePack(pack),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        // 如果正在加载，询问用户是否确定要返回
        if (_isLoading) {
          final result = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text('正在获取语言包'),
              content: Text('数据正在加载中，确定要返回吗？'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text('取消'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text('确定'),
                ),
              ],
            ),
          );
          return result ?? false;
        }
        return true;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.languageProvider.translate('download_language_pack') ??
                '语言包下载',
          ),
          actions: [
            IconButton(
              icon: Icon(Icons.refresh),
              onPressed: _isLoading ? null : _fetchLanguagePacks,
              tooltip: '刷新',
            ),
          ],
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && !_isInitialized) {
      return _buildLoadingState();
    }

    if (_error != null) {
      return _buildErrorState();
    }

    final availableLanguages = widget.languageProvider.availablePackages;

    if (availableLanguages.isEmpty) {
      return _buildEmptyState();
    }

    return Column(
      children: [
        // 顶部提示信息
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(16),
          color: Theme.of(context).primaryColor.withOpacity(0.1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.languageProvider.translate(
                      'language_pack_description',
                    ) ??
                    '选择要下载的语言包，下载后即可在语言设置中切换使用。',
                style: TextStyle(color: Theme.of(context).primaryColor),
              ),
              SizedBox(height: 4),
              Text(
                '共找到 ${availableLanguages.length} 个可用语言包',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).primaryColor.withOpacity(0.7),
                ),
              ),
            ],
          ),
        ),
        // 语言包列表
        Expanded(
          child: RefreshIndicator(
            onRefresh: _fetchLanguagePacks,
            child: ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: availableLanguages.length,
              itemBuilder: (context, index) {
                return _buildLanguagePackItem(availableLanguages[index]);
              },
            ),
          ),
        ),
      ],
    );
  }
}
