import 'package:flutter/material.dart';
import '../../../../config/download_base_pack.dart';
import '../../../../config/language_provider.dart';
import '../../../../config/language_pack.dart';
import '../../../../core/utils/log.dart';

/// 语言包升级/下载页面
/// - 启动时主动去服务器获取可用语言包列表（_fetchLanguagePacks）
/// - 展示三种 UI 状态：加载中、错误、空（已最新）、正常列表
/// - 支持下载/更新语言包，下载中提供本地状态防抖（_downloadingPacks）
/// - 展示下载/更新结果的 SnackBar，并在成功后从待下载列表中移除
class UpgradeLanguagePage extends StatefulWidget {
  /// 语言包 Provider，由外部注入，用于发起请求/下载/多语言文案
  final LanguageProvider languageProvider;

  const UpgradeLanguagePage({super.key, required this.languageProvider});

  @override
  // ignore: library_private_types_in_public_api
  _UpgradeLanguagePageState createState() => _UpgradeLanguagePageState();
}

class _UpgradeLanguagePageState extends State<UpgradeLanguagePage> {
  /// 是否处于“网络请求/下载”的加载中状态
  bool _isLoading = false;

  /// 首次列表是否已经请求完成（用于控制返回拦截）
  bool _isInitialized = false;

  /// 页面级错误消息（获取列表失败时展示）
  String? _error;

  /// 正在下载的语言包 code 集合（用来禁用重复点击、防止重复请求）
  final Set<String> _downloadingPacks = {};

  @override
  void initState() {
    super.initState();
    // 页面创建后立即获取可用语言包列表
    _fetchLanguagePacks();
  }

  @override
  void dispose() {
    // 当前类没有 Stream 等需要释放的资源，这里保留生命周期方法以便后续扩展
    super.dispose();
  }

  // 请求服务器获取可以更新的数据包
  Future<void> _fetchLanguagePacks() async {
    // 组件若已卸载，直接跳过
    if (!mounted) {
      return;
    }

    // 切换到加载中状态并清空错误
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // 通过 Provider 调用接口，拉取可下载/可更新的语言包列表
      final bool success = await widget.languageProvider
          .fetchAvailablePackages();

      if (mounted) {
        setState(() {
          _isLoading = false;
          _isInitialized = true;
          if (!success) {
            // 拉取失败时的文案（多语言）
            _error =
                widget.languageProvider.translate('network_error') ??
                '网络请求失败，请检查网络连接';
          }
        });

        Log.i('UpgradeLanguagePage._fetchLanguagePacks: 获取语言包完成，成功: $success');
      }
    } catch (e, st) {
      // 捕获异常并打印日志
      Log.e(
        'UpgradeLanguagePage._fetchLanguagePacks: 获取语言包异常',
        error: e,
        stackTrace: st,
      );

      if (mounted) {
        setState(() {
          _isLoading = false;
          _isInitialized = true;
          // 映射更友好的错误提示
          _error = _getErrorMessage(e);
        });
      }
    }
  }

  /// 将不同类型的异常/错误转换为更友好的多语言提示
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

    // 默认兜底
    return widget.languageProvider.translate('unknown_error') ??
        '未知错误：$errorStr';
  }

  /// 下载或更新单个语言包
  /// - 使用 _downloadingPacks 防重复
  /// - 根据返回结果展示不同的 SnackBar
  /// - 成功后从 downloadedPackages 中移除（视为已处理）
  Future<void> _downloadLanguagePack(LanguagePack pack) async {
    Log.i('UpgradeLanguagePage._downloadLanguagePack: 开始下载语言包: ${pack.code}');

    if (!mounted) {
      Log.w('UpgradeLanguagePage._downloadLanguagePack: 页面已卸载，取消下载');
      return;
    }

    // 防止重复点击同一个语言包
    if (_downloadingPacks.contains(pack.code)) {
      Log.w(
        'UpgradeLanguagePage._downloadLanguagePack: 语言包正在下载中: ${pack.code}',
      );
      return;
    }

    // 标记该语言包为“下载中”
    setState(() {
      _downloadingPacks.add(pack.code);
    });

    bool success = false;
    String message = '';

    try {
      // 发起下载/更新操作
      success = await widget.languageProvider.downloadPackage(pack);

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
      // 异常处理与提示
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
        // 解除“下载中”状态
        _downloadingPacks.remove(pack.code);
        // 成功后，将该包从“可下载/可更新列表”中移除（视为已处理完毕）
        if (success) {
          widget.languageProvider.downloadedPackages.removeWhere(
            (curPack) => curPack.code == pack.code,
          );
        }
      });

      // 用 SnackBar 提示结果并支持失败重试
      _showDownloadResult(success, message, pack);
    }
  }

  /// 展示下载/更新操作的结果
  /// - 成功：绿底勾；失败：红底错误图标；失败时提供“重试”按钮
  void _showDownloadResult(bool success, String message, LanguagePack pack) {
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

  /// 错误状态 UI：展示失败图标 + 标题 + 详细错误 + 重试按钮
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

  /// 加载中状态 UI：菊花 + 文案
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

  /// 空状态 UI：当没有需要下载/更新的语言包时展示“已是最新”
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 友好提示图标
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
            // “重新检查”与“返回”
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

  /// 构建单个语言包的卡片项
  /// - 左侧：更新图标/语言简写
  /// - 中部：名称/版本信息/本地版本
  /// - 右侧：下载或更新按钮（下载中显示进度圈）
  Widget _buildLanguagePackItem(LanguagePack pack) {
    final isDownloading = _downloadingPacks.contains(pack.code);
    // 如果有本地版本号则视为“更新”，否则为“首次下载”
    final isUpdate = (pack.localVersion != '');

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
                  // 取 code 前缀（如 zh_CN -> ZH）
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
              // 有更新的角标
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
            // code + 版本信息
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
                //注释掉显示当前本地版本
                //因为宽度会超出所以删除
                /*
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
                */
              ],
            ),
            // 下载中显示进度条与文案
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
        // 右侧按钮：下载/更新 或 显示进度圈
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
        // 点击整行也可以触发下载
        onTap: isDownloading ? null : () => _downloadLanguagePack(pack),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 初次加载未完成时禁止直接后退（避免中断首次网络请求）
      canPop: !_isLoading || _isInitialized,
      onPopInvoked: (didPop) async {
        // 若系统尝试返回但被拦截，询问用户是否确认返回（会中断加载）
        if (!didPop && _isLoading && !_isInitialized) {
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
            // 右上角刷新按钮（会重新请求语言包列表）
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

  /// 根据当前状态选择渲染不同的 UI
  /// 1) 初次加载中 -> 加载页
  /// 2) 有错误 -> 错误页
  /// 3) 列表为空 -> 空状态页（已最新）
  /// 4) 否则 -> 正常列表 + 顶部提示卡片
  Widget _buildBody() {
    // 初始加载状态
    if (_isLoading && !_isInitialized) {
      return _buildLoadingState();
    }

    // 错误状态
    if (_error != null) {
      return _buildErrorState();
    }

    // 空状态（无可下载/更新的语言包）
    if (widget.languageProvider.downloadedPackages.isEmpty) {
      return _buildEmptyState();
    }

    // 正常列表状态
    return Column(
      children: [
        // 顶部提示信息卡片：说明用途 + 显示可用数量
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
                // 展示可用语言包数量（支持多语言模版替换）
                widget.languageProvider
                        .translate('available_packs_count')
                        ?.replaceFirst(
                          '{count}',
                          '${widget.languageProvider.downloadedPackages.length}',
                        ) ??
                    '共找到 ${widget.languageProvider.downloadedPackages.length} 个可用语言包',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).primaryColor.withOpacity(0.8),
                ),
              ),
            ],
          ),
        ),

        // 可刷新列表：下拉刷新重新获取语言包列表
        Expanded(
          child: RefreshIndicator(
            onRefresh: _fetchLanguagePacks,
            child: ListView.builder(
              padding: EdgeInsets.symmetric(horizontal: 16),
              itemCount: widget.languageProvider.downloadedPackages.length,
              itemBuilder: (context, index) {
                return _buildLanguagePackItem(
                  widget.languageProvider.downloadedPackages[index],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
