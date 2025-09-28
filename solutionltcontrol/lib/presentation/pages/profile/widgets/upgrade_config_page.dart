import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import '../../../../config/download_base_pack.dart';
import '../../../../config/language_provider.dart';
import '../../../../config/language_pack.dart';
import '../../../../core/utils/log.dart';

class UpgradeConfigPage extends StatefulWidget {
  final LanguageProvider languageProvider;
  final ConfigProvider configProvider;
  const UpgradeConfigPage({
    Key? key,
    required this.configProvider,
    required this.languageProvider,
  }) : super(key: key);

  @override
  _UpgradeConfigPageState createState() => _UpgradeConfigPageState();
}

class _UpgradeConfigPageState extends State<UpgradeConfigPage> {
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _error;
  Set<String> _downloadingPacks = {};

  @override
  void initState() {
    super.initState();
    _fetchLanguagePacks();
  }

  @override
  void dispose() {
    Log.i('UpgradeLanguagePage.dispose: 页面销毁');
    super.dispose();
  }

  // 请求服务器获取可以更新的数据包
  Future<void> _fetchLanguagePacks() async {
    Log.i('UpgradeLanguagePage._fetchLanguagePacks: 开始获取语言包');

    if (!mounted) {
      Log.w('UpgradeLanguagePage._fetchLanguagePacks: 页面已卸载，取消操作');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final bool success = await widget.configProvider.fetchAvailablePackages();

      if (mounted) {
        setState(() {
          _isLoading = false;
          _isInitialized = true;
          if (!success) {
            _error =
                widget.languageProvider.translate('network_error') ??
                '网络请求失败，请检查网络连接';
          }
        });

        Log.i('UpgradeLanguagePage._fetchLanguagePacks: 获取语言包完成，成功: $success');
      }
    } catch (e, st) {
      Log.e(
        'UpgradeLanguagePage._fetchLanguagePacks: 获取语言包异常',
        error: e,
        stackTrace: st,
      );

      if (mounted) {
        setState(() {
          _isLoading = false;
          _isInitialized = true;
          _error = _getErrorMessage(e);
        });
      }
    }
  }

  // 获取错误消息
  String _getErrorMessage(dynamic error) {
    final String errorStr = error.toString();

    // 网络相关错误
    if (errorStr.contains('SocketException') ||
        errorStr.contains('TimeoutException') ||
        errorStr.contains('Connection')) {
      return widget.languageProvider.translate('network_connection_failed') ??
          '网络连接失败，请检查网络设置';
    }

    // 权限相关错误
    if (errorStr.contains('Permission') || errorStr.contains('权限')) {
      return widget.languageProvider.translate('permission_denied') ??
          '权限被拒绝，请检查应用权限';
    }

    // 服务器错误
    if (errorStr.contains('500') ||
        errorStr.contains('502') ||
        errorStr.contains('503')) {
      return widget.languageProvider.translate('server_error') ??
          '服务器暂时不可用，请稍后重试';
    }

    // 默认错误
    return widget.languageProvider.translate('unknown_error') ??
        '未知错误：$errorStr';
  }

  Future<void> _downloadLanguagePack(ConfigPack pack) async {
    Log.i('UpgradeLanguagePage._downloadLanguagePack: 开始下载语言包: ${pack.code}');

    if (!mounted) {
      Log.w('UpgradeLanguagePage._downloadLanguagePack: 页面已卸载，取消下载');
      return;
    }

    // 防止重复下载
    if (_downloadingPacks.contains(pack.code)) {
      Log.w(
        'UpgradeLanguagePage._downloadLanguagePack: 语言包正在下载中: ${pack.code}',
      );
      return;
    }

    setState(() {
      _downloadingPacks.add(pack.code);
    });

    bool success = false;
    String message = '';

    try {
      success = await widget.configProvider.downloadPackage(pack);

      if (success) {
        message =
            widget.languageProvider.translate('download_success') ?? '下载成功';
        Log.i(
          'UpgradeLanguagePage._downloadLanguagePack: 语言包下载成功: ${pack.code}',
        );
      } else {
        message =
            widget.languageProvider.translate('download_failed') ?? '下载失败';
        Log.w(
          'UpgradeLanguagePage._downloadLanguagePack: 语言包下载失败: ${pack.code}',
        );
      }
    } catch (e, st) {
      Log.e(
        'UpgradeLanguagePage._downloadLanguagePack: 下载语言包异常',
        error: e,
        stackTrace: st,
      );
      message =
          widget.languageProvider.translate('download_error') ??
          '下载失败：${_getErrorMessage(e)}';
    }

    if (mounted) {
      setState(() {
        _downloadingPacks.remove(pack.code);
        //移除需要下载的包
        if (success) {
          widget.configProvider.downloadedPackages.removeWhere(
            (curPack) => curPack.code == pack.code,
          );
        }
      });

      // 显示下载结果
      _showDownloadResult(success, message, pack);
    }
  }

  // 显示下载结果
  void _showDownloadResult(bool success, String message, ConfigPack pack) {
    if (!mounted) return;

    final snackBar = SnackBar(
      content: Row(
        children: [
          Icon(
            success ? Icons.check_circle : Icons.error,
            color: Colors.white,
            size: 20,
          ),
          SizedBox(width: 8),
          Expanded(child: Text(message)),
        ],
      ),
      backgroundColor: success ? Colors.green : Colors.red,
      duration: Duration(seconds: success ? 2 : 4),
      action: !success
          ? SnackBarAction(
              label: widget.languageProvider.translate('retry') ?? '重试',
              textColor: Colors.white,
              onPressed: () => _downloadLanguagePack(pack),
            )
          : null,
    );

    ScaffoldMessenger.of(context).showSnackBar(snackBar);
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off_rounded, size: 80, color: Colors.red[300]),
            SizedBox(height: 24),
            Text(
              widget.languageProvider.translate(
                    'fetch_language_packs_failed',
                  ) ??
                  '获取语言包失败',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Colors.red[700],
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red[200]!),
              ),
              child: Text(
                _error ??
                    (widget.languageProvider.translate(
                          'network_connection_failed',
                        ) ??
                        '网络连接失败'),
                style: TextStyle(color: Colors.red[700], fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ),
            SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _fetchLanguagePacks,
              icon: _isLoading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.refresh_rounded),
              label: Text(
                _isLoading
                    ? (widget.languageProvider.translate('retrying') ??
                          '重试中...')
                    : (widget.languageProvider.translate('retry') ?? '重试'),
              ),
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(strokeWidth: 3),
          SizedBox(height: 24),
          Text(
            widget.languageProvider.translate('loading_language_packs') ??
                '正在获取语言包...',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(height: 8),
          Text(
            widget.languageProvider.translate('please_wait') ?? '请稍候',
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 更好看的图标
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.green[50],
                shape: BoxShape.circle,
                border: Border.all(color: Colors.green[200]!, width: 2),
              ),
              child: Icon(
                Icons.check_circle_outline_rounded,
                size: 60,
                color: Colors.green[500],
              ),
            ),
            SizedBox(height: 32),
            Text(
              widget.languageProvider.translate('all_up_to_date') ??
                  '所有语言包都是最新版本',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Colors.green[700],
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 16),
            Text(
              widget.languageProvider.translate('no_updates_available') ??
                  '当前没有可下载或更新的语言包',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _isLoading ? null : _fetchLanguagePacks,
                  icon: _isLoading
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(Icons.refresh_rounded),
                  label: Text(
                    widget.languageProvider.translate('check_again') ?? '重新检查',
                  ),
                ),
                SizedBox(width: 16),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.arrow_back_rounded),
                  label: Text(
                    widget.languageProvider.translate('back') ?? '返回',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguagePackItem(ConfigPack pack) {
    final isDownloading = _downloadingPacks.contains(pack.code);
    //如果还没有记录这个语言已经下载了就是需要下载
    //如果有本地版本则是更新否则是下载
    final isUpdate = (pack.localVersion != '');
    // pack.needsUpdate;

    return Card(
      margin: EdgeInsets.only(bottom: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: EdgeInsets.all(16),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: isUpdate
              ? Colors.orange[100]
              : Theme.of(context).primaryColor.withOpacity(0.1),
          child: isUpdate
              ? Icon(
                  Icons.system_update_rounded,
                  color: Colors.orange[700],
                  size: 24,
                )
              : Text(
                  pack.code.split('_')[0].toUpperCase(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Theme.of(context).primaryColor,
                  ),
                ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                pack.name.isNotEmpty ? pack.name : pack.code,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
              ),
            ),
            if (isUpdate) ...[
              SizedBox(width: 8),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  widget.languageProvider.translate('update_available') ??
                      '有更新',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.code, size: 14, color: Colors.grey[600]),
                SizedBox(width: 4),
                Text(
                  pack.code,
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontFamily: 'monospace',
                  ),
                ),
                SizedBox(width: 16),
                Icon(Icons.tag, size: 14, color: Colors.grey[600]),
                SizedBox(width: 4),
                Text(
                  'v${pack.version}',
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (isUpdate && pack.localVersion != null) ...[
                  SizedBox(width: 8),
                  Text(
                    '← v${pack.localVersion}',
                    style: TextStyle(
                      color: Colors.orange[600],
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
            if (isDownloading) ...[
              SizedBox(height: 12),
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
                    isUpdate
                        ? (widget.languageProvider.translate('updating') ??
                              '正在更新...')
                        : (widget.languageProvider.translate('downloading') ??
                              '正在下载...'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).primaryColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        trailing: isDownloading
            ? Container(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Theme.of(context).primaryColor,
                  ),
                ),
              )
            : IconButton(
                icon: Icon(
                  isUpdate
                      ? Icons.system_update_rounded
                      : Icons.download_rounded,
                  size: 24,
                ),
                tooltip: isUpdate
                    ? (widget.languageProvider.translate('update') ?? '更新')
                    : (widget.languageProvider.translate('download') ?? '下载'),
                onPressed: () => _downloadLanguagePack(pack),
                style: IconButton.styleFrom(
                  backgroundColor: Theme.of(
                    context,
                  ).primaryColor.withOpacity(0.1),
                  foregroundColor: Theme.of(context).primaryColor,
                ),
              ),
        onTap: isDownloading ? null : () => _downloadLanguagePack(pack),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isLoading || _isInitialized,
      onPopInvoked: (didPop) async {
        if (!didPop && _isLoading && !_isInitialized) {
          // 如果正在初始加载，询问用户是否确定要返回
          final result = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(
                widget.languageProvider.translate('loading_in_progress') ??
                    '正在获取语言包',
              ),
              content: Text(
                widget.languageProvider.translate('loading_confirmation') ??
                    '数据正在加载中，确定要返回吗？',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(
                    widget.languageProvider.translate('cancel') ?? '取消',
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(
                    widget.languageProvider.translate('confirm') ?? '确定',
                  ),
                ),
              ],
            ),
          );

          if (result == true) {
            Navigator.of(context).pop();
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.languageProvider.translate('download_language_pack') ??
                '语言包下载',
          ),
          actions: [
            IconButton(
              icon: Icon(Icons.refresh_rounded),
              onPressed: _isLoading ? null : _fetchLanguagePacks,
              tooltip: widget.languageProvider.translate('refresh') ?? '刷新',
            ),
          ],
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    // 初始加载状态
    if (_isLoading && !_isInitialized) {
      return _buildLoadingState();
    }

    // 错误状态
    if (_error != null) {
      return _buildErrorState();
    }

    //设置需要下载的语言包

    // 空状态
    if (widget.configProvider.downloadedPackages.isEmpty) {
      return _buildEmptyState();
    }

    // 正常列表状态
    return Column(
      children: [
        // 顶部提示信息
        Container(
          width: double.infinity,
          margin: EdgeInsets.all(16),
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).primaryColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Theme.of(context).primaryColor.withOpacity(0.2),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Theme.of(context).primaryColor,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.languageProvider.translate(
                            'language_pack_description',
                          ) ??
                          '选择要下载的语言包，下载后即可在语言设置中切换使用。',
                      style: TextStyle(
                        color: Theme.of(context).primaryColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                widget.languageProvider
                        .translate('available_packs_count')
                        ?.replaceFirst(
                          '{count}',
                          '${widget.configProvider.downloadedPackages.length}',
                        ) ??
                    '共找到 ${widget.configProvider.downloadedPackages.length} 个可用语言包',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).primaryColor.withOpacity(0.8),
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
              padding: EdgeInsets.symmetric(horizontal: 16),
              itemCount: widget.configProvider.downloadedPackages.length,
              itemBuilder: (context, index) {
                return _buildLanguagePackItem(
                  widget.configProvider.downloadedPackages[index],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
