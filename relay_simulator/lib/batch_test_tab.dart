import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'diagnostic_export.dart';

enum BatchRunState { idle, starting, running, pausing, paused, ending }

class BatchTestTab extends StatefulWidget {
  const BatchTestTab({
    super.key,
    required this.serverController,
    required this.secretController,
  });

  final TextEditingController serverController;
  final TextEditingController secretController;

  @override
  State<BatchTestTab> createState() => _BatchTestTabState();
}

class _BatchTestTabState extends State<BatchTestTab> {
  static const _prefsKey = 'relay_batch_test_state_v1';
  static const _firstImei = '861234567890001';

  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  final _intervalController = TextEditingController(text: '1000');
  final _concurrencyController = TextEditingController(text: '20');
  final _client = http.Client();
  final _random = Random();
  final List<BatchDevice> _devices = [];
  final List<String> _logs = [];
  final Map<String, int> _errorKinds = {};

  String _nextImei = _firstImei;
  String? _token;
  String _loggedInAccount = '';
  BatchRunState _runState = BatchRunState.idle;
  bool _loading = true;
  bool _creating = false;
  bool _saveReports = false;
  bool _passwordVisible = false;
  int _operationDone = 0;
  int _operationTotal = 0;
  int _attempted = 0;
  int _succeeded = 0;
  int _failed = 0;
  int _controlErrors = 0;
  int _skipped = 0;
  int _inFlight = 0;
  int _peakInFlight = 0;
  int _totalLatencyMs = 0;
  int _maxLatencyMs = 0;
  DateTime? _startedAt;
  DateTime? _pausedAt;
  Duration _pausedDuration = Duration.zero;
  Timer? _uiTimer;
  Future<void>? _activeCycle;
  int _nextDeviceIndex = 0;
  String _runId = '';

  bool get _isBusy =>
      _creating ||
      _runState == BatchRunState.starting ||
      _runState == BatchRunState.pausing ||
      _runState == BatchRunState.ending;

  bool get _hasActiveTest =>
      _runState == BatchRunState.running ||
      _runState == BatchRunState.paused ||
      _runState == BatchRunState.pausing;

  int get _intervalMs =>
      (int.tryParse(_intervalController.text.trim()) ?? 1000).clamp(1, 60000);

  int get _maxConcurrency =>
      (int.tryParse(_concurrencyController.text.trim()) ?? 20).clamp(1, 1000);

  Duration get _effectiveElapsed {
    if (_startedAt == null) return Duration.zero;
    final end = _runState == BatchRunState.paused && _pausedAt != null
        ? _pausedAt!
        : DateTime.now();
    final value = end.difference(_startedAt!) - _pausedDuration;
    return value.isNegative ? Duration.zero : value;
  }

  double get _requestsPerSecond {
    final seconds = _effectiveElapsed.inMilliseconds / 1000;
    return seconds <= 0 ? 0 : _attempted / seconds;
  }

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    _client.close();
    _accountController.dispose();
    _passwordController.dispose();
    _intervalController.dispose();
    _concurrencyController.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        _accountController.text = data['account'] as String? ?? '';
        _intervalController.text = '${data['intervalMs'] ?? 1000}';
        _concurrencyController.text = '${data['concurrency'] ?? 20}';
        _nextImei = data['nextImei'] as String? ?? _firstImei;
        _saveReports = data['saveReports'] as bool? ?? false;
        _devices.addAll(
          (data['devices'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .map(BatchDevice.fromJson),
        );
      } catch (_) {
        _appendLog('批量测试配置读取失败，已使用默认配置。', refresh: false);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'account': _accountController.text.trim(),
        'intervalMs': _intervalMs,
        'concurrency': _maxConcurrency,
        'nextImei': _nextImei,
        'saveReports': _saveReports,
        'devices': _devices.map((device) => device.toJson()).toList(),
      }),
    );
  }

  String get _serverUrl =>
      widget.serverController.text.trim().replaceFirst(RegExp(r'/+$'), '');

  void _appendLog(String message,
      {bool refresh = true, String level = 'INFO'}) {
    final now = DateTime.now();
    _logs.insert(0, '[${now.toIso8601String()}][$level] $message');
    if (_logs.length > 5000) _logs.removeLast();
    if (refresh && mounted) setState(() {});
  }

  Future<void> _exportDiagnostics() async {
    final now = DateTime.now();
    final stamp = now.toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final fileName = 'relay-batch-diagnostics-$stamp.json';
    try {
      final completedRequests = _succeeded + _failed;
      final averageLatency =
          completedRequests == 0 ? 0 : _totalLatencyMs / completedRequests;
      final payload = <String, dynamic>{
        'schemaVersion': 1,
        'exportedAt': now.toIso8601String(),
        'runId': _runId,
        'serverUrl': _serverUrl,
        'runState': _stateLabel(),
        'config': {
          'deviceCount': _devices.length,
          'intervalMs': _intervalMs,
          'maxConcurrency': _maxConcurrency,
          'saveReports': _saveReports,
        },
        'summary': {
          'attempted': _attempted,
          'succeeded': _succeeded,
          'failed': _failed,
          'skipped': _skipped,
          'controlErrors': _controlErrors,
          'inFlight': _inFlight,
          'peakInFlight': _peakInFlight,
          'averageLatencyMs': averageLatency,
          'maxLatencyMs': _maxLatencyMs,
          'elapsedMs': _effectiveElapsed.inMilliseconds,
          'requestsPerSecond': _requestsPerSecond,
          'errorKinds': _errorKinds,
        },
        'devices': _devices.map((device) => device.diagnosticsJson()).toList(),
        // 内部按新到旧显示，导出时恢复为时间正序，方便 AI 分析因果链。
        'logs': _logs.reversed.toList(),
      };
      final path = await saveDiagnosticFile(
        fileName,
        const JsonEncoder.withIndent('  ').convert(payload),
      );
      _appendLog('诊断日志已导出：$path');
    } catch (error, stackTrace) {
      _appendLog(
        '诊断日志导出失败：$error\n$stackTrace',
        level: 'ERROR',
      );
    }
  }

  Future<ApiResult> _post(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = false,
  }) async {
    if (_serverUrl.isEmpty) {
      return const ApiResult(false, 0, '服务器地址不能为空');
    }
    try {
      final response = await _client
          .post(
            Uri.parse('$_serverUrl$path'),
            headers: {
              'Content-Type': 'application/json',
              if (authenticated && _token != null)
                'Authorization': 'Bearer $_token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      return ApiResult.fromResponse(response);
    } on TimeoutException {
      return const ApiResult(false, 0, '请求超时', errorCode: 'TIMEOUT');
    } catch (error) {
      return ApiResult(false, 0, '$error', errorCode: 'NETWORK');
    }
  }

  Future<ApiResult> _get(String path) async {
    try {
      final response = await _client.get(
        Uri.parse('$_serverUrl$path'),
        headers: {
          'Accept': 'application/json',
          if (_token != null) 'Authorization': 'Bearer $_token',
        },
      ).timeout(const Duration(seconds: 15));
      return ApiResult.fromResponse(response);
    } on TimeoutException {
      return const ApiResult(false, 0, '请求超时', errorCode: 'TIMEOUT');
    } catch (error) {
      return ApiResult(false, 0, '$error', errorCode: 'NETWORK');
    }
  }

  Future<ApiResult> _snapshotContaining(List<String> expectedImeis) async {
    ApiResult latest = const ApiResult(false, 0, '读取设备列表失败');
    final expected = expectedImeis.toSet();
    for (var attempt = 0; attempt < 5; attempt++) {
      latest = await _get('/api/monitorBoard/snapshot');
      if (!latest.success) return latest;
      final rows = ((latest.data?['Data'] as Map<String, dynamic>?)?['Devices']
                  as List<dynamic>? ??
              [])
          .whereType<Map<String, dynamic>>();
      final found = rows.map((row) => '${row['HardwareId']}').toSet();
      if (expected.every(found.contains)) return latest;
      if (attempt < 4) {
        // 服务端快照最多缓存数秒，批量绑定后等待缓存自然刷新。
        await Future<void>.delayed(const Duration(milliseconds: 900));
      }
    }
    return latest;
  }

  bool _isKnownBatchImei(String value) {
    if (value.length != 15) return false;
    final imei = BigInt.tryParse(value);
    final next = BigInt.tryParse(_nextImei);
    if (imei == null || next == null) return false;
    return imei >= BigInt.parse(_firstImei) && imei < next;
  }

  Future<bool> _login({bool force = false}) async {
    final account = _accountController.text.trim();
    final password = _passwordController.text;
    if (account.isEmpty || password.isEmpty || _serverUrl.isEmpty) {
      _appendLog('请先填写服务器地址、账号和密码。');
      return false;
    }
    if (!force && _token != null && _loggedInAccount == account) return true;

    final result = await _post('/api/auth/login', {
      'UserCode': account,
      'UserPwd': password,
    });
    final token = result.data?['Token'] as String?;
    if (!result.success || token == null || token.isEmpty) {
      _token = null;
      _appendLog('登录失败：${result.message}');
      return false;
    }
    _token = token;
    _loggedInAccount = account;
    _appendLog('账号 $account 登录成功。');
    await _saveState();
    return true;
  }

  Future<int?> _askDeviceCount() async {
    final controller = TextEditingController(text: '10');
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('创建模拟设备'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: '本次创建数量（1～10000）',
            helperText: '起始编号：$_nextImei',
          ),
          onSubmitted: (_) {
            final value = int.tryParse(controller.text);
            if (value != null && value >= 1 && value <= 10000) {
              Navigator.pop(dialogContext, value);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text);
              if (value == null || value < 1 || value > 10000) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('请输入 1～10000 之间的数量')),
                );
                return;
              }
              Navigator.pop(dialogContext, value);
            },
            child: const Text('创建并激活'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _createDevices() async {
    if (_hasActiveTest || _isBusy) return;
    final count = await _askDeviceCount();
    if (count == null || !mounted) return;
    setState(() => _creating = true);
    if (!await _login()) {
      if (mounted) setState(() => _creating = false);
      return;
    }

    final start = BigInt.parse(_nextImei);
    final imeis =
        List.generate(count, (index) => '${start + BigInt.from(index)}');
    _nextImei = '${start + BigInt.from(count)}';
    _operationDone = 0;
    _operationTotal = count * 2 + 1;
    _appendLog('开始创建 $count 台设备，编号 ${imeis.first}～${imeis.last}。');
    await _saveState();

    var bindFailures = 0;
    await runConcurrent(imeis, min(_maxConcurrency, 20), (imei) async {
      final result = await _post(
        '/api/monitorBoard/bindRelay',
        {'HardwareId': imei, 'Name': '性能测试设备-$imei'},
        authenticated: true,
      );
      // 重试或上次中断时，已绑定设备会在随后 snapshot 中被恢复。
      if (!result.success && !result.message.contains('已被绑定')) {
        bindFailures++;
        _appendLog('$imei 创建失败：${result.message}', refresh: false);
      }
      _operationDone++;
      if (mounted && _operationDone % 5 == 0) setState(() {});
    });

    final snapshot = await _snapshotContaining(imeis);
    _operationDone++;
    if (!snapshot.success) {
      _appendLog('读取设备列表失败：${snapshot.message}');
      if (mounted) setState(() => _creating = false);
      return;
    }
    final rows = ((snapshot.data?['Data'] as Map<String, dynamic>?)?['Devices']
                as List<dynamic>? ??
            [])
        .whereType<Map<String, dynamic>>();
    final byHardwareId = {
      for (final row in rows) '${row['HardwareId']}': row,
    };

    final requestedDevices = <BatchDevice>[];
    for (final imei in imeis) {
      final row = byHardwareId[imei];
      if (row == null) continue;
      final device = BatchDevice.fromSnapshot(row);
      requestedDevices.add(device);
      final existing = _devices.indexWhere((item) => item.hardwareId == imei);
      if (existing >= 0) {
        _devices[existing] = device;
      } else {
        _devices.add(device);
      }
    }

    _operationTotal = count + 1 + requestedDevices.length;

    var activated = 0;
    var activationFailures = 0;
    await runConcurrent(requestedDevices, min(_maxConcurrency, 20),
        (device) async {
      final result = await _post(
        '/api/monitorBoard/activate',
        {'BusinessDeviceId': device.businessDeviceId},
        authenticated: true,
      );
      if (result.success) {
        device.activated = true;
        activated++;
      } else {
        activationFailures++;
        device.lastError = result.message;
        _appendLog('${device.hardwareId} 激活失败：${result.message}',
            refresh: false);
      }
      _operationDone++;
      if (mounted && _operationDone % 5 == 0) setState(() {});
    });

    await _saveState();
    _appendLog(
      '设备处理完成：找到 ${requestedDevices.length}/$count，激活 $activated，创建失败 $bindFailures，激活失败 $activationFailures。',
    );
    if (mounted) {
      setState(() {
        _creating = false;
        _operationDone = 0;
        _operationTotal = 0;
      });
    }
  }

  Future<void> _refreshDevices() async {
    if (_isBusy || _hasActiveTest || !await _login()) return;
    setState(() => _creating = true);
    final result = await _get('/api/monitorBoard/snapshot');
    if (result.success) {
      final rows = ((result.data?['Data'] as Map<String, dynamic>?)?['Devices']
                  as List<dynamic>? ??
              [])
          .whereType<Map<String, dynamic>>()
          .where((row) => _isKnownBatchImei('${row['HardwareId']}'));
      _devices
        ..clear()
        ..addAll(rows.map(BatchDevice.fromSnapshot));
      if (_devices.isNotEmpty) {
        final maxImei = _devices
            .map((device) => BigInt.parse(device.hardwareId))
            .reduce((left, right) => left > right ? left : right);
        final persistedNext = BigInt.tryParse(_nextImei) ?? BigInt.zero;
        if (maxImei >= persistedNext) _nextImei = '${maxImei + BigInt.one}';
      }
      await _saveState();
      _appendLog('已刷新 ${_devices.length} 台批量测试设备。');
    } else {
      _appendLog('刷新失败：${result.message}');
    }
    if (mounted) setState(() => _creating = false);
  }

  void _resetStatistics() {
    _attempted = 0;
    _succeeded = 0;
    _failed = 0;
    _controlErrors = 0;
    _skipped = 0;
    _inFlight = 0;
    _peakInFlight = 0;
    _totalLatencyMs = 0;
    _maxLatencyMs = 0;
    _errorKinds.clear();
    _startedAt = DateTime.now();
    _pausedAt = null;
    _pausedDuration = Duration.zero;
    _runId = 'batch-${DateTime.now().toUtc().toIso8601String()}';
    for (final device in _devices) {
      device.resetStatistics();
      device.sessionId = null;
      device.lastError = '';
    }
  }

  Future<void> _startTest() async {
    if (_isBusy || _hasActiveTest) return;
    if (_devices.isEmpty) {
      _appendLog('请先创建模拟设备。');
      return;
    }
    if (widget.secretController.text.isEmpty) {
      _appendLog('共享密钥不能为空。');
      return;
    }
    setState(() => _runState = BatchRunState.starting);
    if (!await _login()) {
      if (mounted) setState(() => _runState = BatchRunState.idle);
      return;
    }

    _resetStatistics();
    final candidates = _devices.where((device) => device.activated).toList();
    _operationDone = 0;
    _operationTotal = candidates.length;
    var startFailures = 0;
    await runConcurrent(candidates, min(_maxConcurrency, 20), (device) async {
      final result = await _post(
        '/api/monitorBoard/measurement/start',
        {'BusinessDeviceId': device.businessDeviceId},
        authenticated: true,
      );
      final session = result.data?['Data'] as Map<String, dynamic>?;
      final sessionId = (session?['SessionId'] as num?)?.toInt();
      if (result.success && sessionId != null) {
        device.sessionId = sessionId;
        device.testSessionId = sessionId;
      } else {
        startFailures++;
        device.lastError = result.message;
        _appendLog('${device.hardwareId} 启动测量失败：${result.message}',
            refresh: false);
      }
      _operationDone++;
      if (mounted && _operationDone % 5 == 0) setState(() {});
    });
    final active = _devices.where((device) => device.sessionId != null).length;
    if (active == 0) {
      _appendLog('没有设备成功启动，测试已取消。');
      if (mounted) setState(() => _runState = BatchRunState.idle);
      return;
    }

    _runState = BatchRunState.running;
    _operationDone = 0;
    _operationTotal = 0;
    _startUiTimer();
    _scheduleSending();
    _appendLog(
        '批量测试开始：$active 台设备，worker 间隔 $_intervalMs ms，配置并发 $_maxConcurrency，'
        '实际 worker ${min(active, _maxConcurrency)}，启动失败 $startFailures。');
    if (mounted) setState(() {});
  }

  void _startUiTimer() {
    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  void _scheduleSending() {
    final active =
        _devices.where((device) => device.sessionId != null).toList();
    if (_runState != BatchRunState.running || active.isEmpty) return;
    _nextDeviceIndex = 0;
    final workerCount = min(_maxConcurrency, active.length);
    final future = Future.wait(List.generate(workerCount, (_) async {
      while (_runState == BatchRunState.running) {
        final device = active[_nextDeviceIndex++ % active.length];
        await _sendDevice(device);
        if (_runState == BatchRunState.running) {
          await Future<void>.delayed(Duration(milliseconds: _intervalMs));
        }
      }
    })).then<void>((_) {});
    _activeCycle = future;
    future.whenComplete(() {
      if (identical(_activeCycle, future)) _activeCycle = null;
    });
  }

  Future<void> _sendDevice(BatchDevice device) async {
    if (_runState != BatchRunState.running) {
      _skipped++;
      device.skipped++;
      return;
    }
    final frame = buildBatchFrame(_random);
    final timestamp = DateTime.now().toUtc().toIso8601String();
    final signature = signBatchPayload(
      widget.secretController.text,
      timestamp,
      frame,
    );
    final watch = Stopwatch()..start();
    _attempted++;
    _inFlight++;
    _peakInFlight = max(_peakInFlight, _inFlight);
    device.attempted++;
    device.inFlight++;
    final result = await _post('/api/relayIngest/upload', {
      'HardwareId': device.hardwareId,
      'PayloadHex': hexBytes(frame),
      'Timestamp': timestamp,
      'Signature': signature,
    });
    watch.stop();
    _inFlight--;
    device.inFlight--;
    _totalLatencyMs += watch.elapsedMilliseconds;
    _maxLatencyMs = max(_maxLatencyMs, watch.elapsedMilliseconds);
    device.totalLatencyMs += watch.elapsedMilliseconds;
    device.maxLatencyMs = max(device.maxLatencyMs, watch.elapsedMilliseconds);
    if (result.success) {
      _succeeded++;
      device.succeeded++;
    } else {
      _failed++;
      device.failed++;
      device.lastError = result.message;
      final kind = result.errorCode.isNotEmpty
          ? result.errorCode
          : result.statusCode == 0
              ? 'NETWORK'
              : 'HTTP_${result.statusCode}';
      _errorKinds[kind] = (_errorKinds[kind] ?? 0) + 1;
      _appendLog(
        '上传失败 device=${device.hardwareId} session=${device.sessionId} '
        'http=${result.statusCode} code=$kind latencyMs=${watch.elapsedMilliseconds} '
        'message=${result.message}',
        refresh: false,
        level: 'ERROR',
      );
    }
  }

  Future<void> _togglePause() async {
    if (_runState == BatchRunState.running) {
      setState(() => _runState = BatchRunState.pausing);
      _pausedAt = DateTime.now();
      await _activeCycle;
      final active =
          _devices.where((device) => device.sessionId != null).toList();
      await runConcurrent(active, min(_maxConcurrency, 20), (device) async {
        final result = await _post(
          '/api/monitorBoard/measurement/pause',
          {'SessionId': device.sessionId},
          authenticated: true,
        );
        if (!result.success) {
          _controlErrors++;
          _errorKinds['CONTROL_PAUSE'] =
              (_errorKinds['CONTROL_PAUSE'] ?? 0) + 1;
        }
      });
      _runState = BatchRunState.paused;
      _appendLog('测试已暂停。进行中的请求已完成，但不再派发新请求。');
      if (mounted) setState(() {});
      return;
    }
    if (_runState != BatchRunState.paused) return;
    setState(() => _runState = BatchRunState.starting);
    final active =
        _devices.where((device) => device.sessionId != null).toList();
    var failures = 0;
    await runConcurrent(active, min(_maxConcurrency, 20), (device) async {
      final result = await _post(
        '/api/monitorBoard/measurement/resume',
        {'SessionId': device.sessionId},
        authenticated: true,
      );
      if (!result.success) failures++;
    });
    if (_pausedAt != null) {
      _pausedDuration += DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
    }
    _runState = BatchRunState.running;
    _scheduleSending();
    _controlErrors += failures;
    _appendLog('测试已继续，恢复失败 $failures 台。');
    if (mounted) setState(() {});
  }

  Future<void> _endTest() async {
    if (_runState != BatchRunState.running &&
        _runState != BatchRunState.paused) {
      return;
    }
    setState(() => _runState = BatchRunState.ending);
    _uiTimer?.cancel();
    await _activeCycle;
    final active =
        _devices.where((device) => device.sessionId != null).toList();
    _operationDone = 0;
    _operationTotal = active.length;
    var controlFailures = 0;
    final reportStamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    await runConcurrent(active, min(_maxConcurrency, 20), (device) async {
      final finish = await _post(
        '/api/monitorBoard/measurement/finish',
        {'SessionId': device.sessionId},
        authenticated: true,
      );
      if (!finish.success) {
        controlFailures++;
        device.lastError = finish.message;
      } else if (_saveReports && device.succeeded > 0) {
        final save = await _post(
          '/api/monitorBoard/measurement/save',
          {
            'SessionId': device.sessionId,
            'ReportName': '批量性能测试-$reportStamp-${device.hardwareId}',
          },
          authenticated: true,
        );
        if (!save.success) controlFailures++;
      } else {
        // 性能测试默认不保留大量报告；清理会话后可立即开始下一轮。
        final discard = await _post(
          '/api/monitorBoard/measurement/discard',
          {'SessionId': device.sessionId},
          authenticated: true,
        );
        if (!discard.success && !finish.message.contains('不生产报告')) {
          controlFailures++;
          device.lastError = discard.message;
        }
      }
      device.sessionId = null;
      _operationDone++;
      if (mounted && _operationDone % 5 == 0) setState(() {});
    });
    _runState = BatchRunState.idle;
    _operationDone = 0;
    _operationTotal = 0;
    _controlErrors += controlFailures;
    _appendLog(
      '测试结束：请求 $_attempted，成功 $_succeeded，错误 $_failed，跳过 $_skipped，控制操作失败 $_controlErrors。',
    );
    if (mounted) setState(() {});
  }

  String _stateLabel() {
    switch (_runState) {
      case BatchRunState.idle:
        return '未开始';
      case BatchRunState.starting:
        return '正在启动';
      case BatchRunState.running:
        return '运行中';
      case BatchRunState.pausing:
        return '正在暂停';
      case BatchRunState.paused:
        return '已暂停';
      case BatchRunState.ending:
        return '正在结束';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final completedRequests = _succeeded + _failed;
    final averageLatency =
        completedRequests == 0 ? 0 : _totalLatencyMs / completedRequests;
    final errorSummary = _errorKinds.entries
        .map((entry) => '${entry.key}: ${entry.value}')
        .join('  ');
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _BatchPanel(
          title: '账号与压测配置',
          icon: Icons.manage_accounts_outlined,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: widget.serverController,
                      enabled: !_hasActiveTest && !_isBusy,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: '服务器地址',
                        prefixIcon: Icon(Icons.link),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: widget.secretController,
                      enabled: !_hasActiveTest && !_isBusy,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: '中转共享密钥',
                        prefixIcon: Icon(Icons.key_outlined),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _accountController,
                      enabled: !_hasActiveTest && !_isBusy,
                      decoration: const InputDecoration(
                        labelText: '账号或邮箱',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _passwordController,
                      enabled: !_hasActiveTest && !_isBusy,
                      obscureText: !_passwordVisible,
                      decoration: InputDecoration(
                        labelText: '密码（不会保存）',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                              () => _passwordVisible = !_passwordVisible),
                          icon: Icon(_passwordVisible
                              ? Icons.visibility_off
                              : Icons.visibility),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _intervalController,
                      enabled: !_hasActiveTest && !_isBusy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: '每个并发 worker 请求间隔（毫秒，1～60000）',
                        prefixIcon: Icon(Icons.timer_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _concurrencyController,
                      enabled: !_hasActiveTest && !_isBusy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: '客户端最大并发（1～1000）',
                        prefixIcon: Icon(Icons.hub_outlined),
                      ),
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _saveReports,
                enabled: !_hasActiveTest && !_isBusy,
                onChanged: (value) {
                  setState(() => _saveReports = value ?? false);
                  _saveState();
                },
                title: const Text('结束时保存每台设备的测试报告'),
                subtitle: const Text('默认关闭，避免大量报告封存影响纯上传性能测试；关闭时结束后清理测试会话。'),
              ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          _isBusy || _hasActiveTest ? null : _createDevices,
                      icon: const Icon(Icons.add_to_queue),
                      label: Text(_creating ? '创建激活中...' : '创建模拟设备'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed:
                        _isBusy || _hasActiveTest ? null : _refreshDevices,
                    icon: const Icon(Icons.refresh),
                    label: const Text('刷新设备'),
                  ),
                ],
              ),
              if (_operationTotal > 0) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                    value: _operationDone / _operationTotal),
                const SizedBox(height: 4),
                Text('进度 $_operationDone / $_operationTotal'),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _BatchPanel(
          title: '测试控制',
          icon: Icons.speed,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: _runState == BatchRunState.idle && !_isBusy
                        ? _startTest
                        : null,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('开始'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _runState == BatchRunState.running ||
                            _runState == BatchRunState.paused
                        ? _togglePause
                        : null,
                    icon: Icon(_runState == BatchRunState.paused
                        ? Icons.play_arrow
                        : Icons.pause),
                    label:
                        Text(_runState == BatchRunState.paused ? '继续' : '停止'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _runState == BatchRunState.running ||
                            _runState == BatchRunState.paused
                        ? _endTest
                        : null,
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: const Text('结束'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _logs.isEmpty && _attempted == 0
                        ? null
                        : _exportDiagnostics,
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('导出诊断日志'),
                  ),
                  Chip(
                    avatar: Icon(
                      _runState == BatchRunState.running
                          ? Icons.circle
                          : Icons.circle_outlined,
                      size: 14,
                      color: _runState == BatchRunState.running
                          ? Colors.green
                          : null,
                    ),
                    label: Text(_stateLabel()),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _Metric(label: '设备', value: '${_devices.length}'),
                  _Metric(label: '请求记录', value: '$_attempted'),
                  _Metric(
                      label: '成功', value: '$_succeeded', color: Colors.green),
                  _Metric(label: '错误', value: '$_failed', color: Colors.red),
                  _Metric(
                      label: '控制错误',
                      value: '$_controlErrors',
                      color: Colors.deepOrange),
                  _Metric(
                      label: '跳过', value: '$_skipped', color: Colors.orange),
                  _Metric(label: '进行中', value: '$_inFlight'),
                  _Metric(label: '峰值并发', value: '$_peakInFlight'),
                  _Metric(
                      label: '实际 RPS',
                      value: _requestsPerSecond.toStringAsFixed(1)),
                  _Metric(
                      label: '平均延迟',
                      value: '${averageLatency.toStringAsFixed(1)} ms'),
                  _Metric(label: '最大延迟', value: '$_maxLatencyMs ms'),
                  _Metric(
                      label: '运行时间',
                      value:
                          '${(_effectiveElapsed.inMilliseconds / 1000).toStringAsFixed(1)} s'),
                ],
              ),
              if (errorSummary.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('错误分类：$errorSummary',
                    style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _BatchPanel(
          title: '模拟设备（下一个编号：$_nextImei）',
          icon: Icons.devices_other,
          child: SizedBox(
            height: 220,
            child: _devices.isEmpty
                ? const Center(child: Text('尚未创建批量测试设备'))
                : ListView.separated(
                    itemCount: _devices.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final device = _devices[index];
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          device.activated ? Icons.check_circle : Icons.error,
                          color: device.activated ? Colors.green : Colors.red,
                        ),
                        title: Text(device.hardwareId),
                        subtitle: Text(
                          '请求 ${device.attempted}  成功 ${device.succeeded}  '
                          '失败 ${device.failed}  跳过 ${device.skipped}  '
                          '进行中 ${device.inFlight}  '
                          '平均 ${device.averageLatencyMs.toStringAsFixed(1)} ms  '
                          '最大 ${device.maxLatencyMs} ms'
                          '${device.lastError.isEmpty ? '' : '  ${device.lastError}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(device.sessionId == null ? '待机' : '测试中'),
                      );
                    },
                  ),
          ),
        ),
        const SizedBox(height: 12),
        _BatchPanel(
          title: '批量测试日志',
          icon: Icons.subject,
          child: SizedBox(
            height: 180,
            child: _logs.isEmpty
                ? const Center(child: Text('暂无日志'))
                : ListView.separated(
                    itemCount: _logs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: SelectableText(
                        _logs[index],
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 96),
      ],
    );
  }
}

class BatchDevice {
  BatchDevice({
    required this.hardwareId,
    required this.businessDeviceId,
    required this.deviceId,
    required this.activated,
  });

  factory BatchDevice.fromJson(Map<String, dynamic> json) => BatchDevice(
        hardwareId: json['hardwareId'] as String? ?? '',
        businessDeviceId: json['businessDeviceId'] as String? ?? '',
        deviceId: (json['deviceId'] as num?)?.toInt() ?? 0,
        activated: json['activated'] as bool? ?? false,
      );

  factory BatchDevice.fromSnapshot(Map<String, dynamic> json) {
    final activation = json['Activation'] as Map<String, dynamic>?;
    return BatchDevice(
      hardwareId: '${json['HardwareId'] ?? ''}',
      businessDeviceId: '${json['BusinessDeviceId'] ?? ''}',
      deviceId: (json['DeviceId'] as num?)?.toInt() ?? 0,
      activated: activation?['IsActive'] == true,
    );
  }

  final String hardwareId;
  final String businessDeviceId;
  final int deviceId;
  bool activated;
  int? sessionId;
  int? testSessionId;
  int attempted = 0;
  int succeeded = 0;
  int failed = 0;
  int skipped = 0;
  int inFlight = 0;
  int totalLatencyMs = 0;
  int maxLatencyMs = 0;
  String lastError = '';

  double get averageLatencyMs =>
      succeeded + failed == 0 ? 0 : totalLatencyMs / (succeeded + failed);

  void resetStatistics() {
    attempted = 0;
    succeeded = 0;
    failed = 0;
    skipped = 0;
    inFlight = 0;
    totalLatencyMs = 0;
    maxLatencyMs = 0;
    testSessionId = null;
  }

  Map<String, dynamic> diagnosticsJson() => {
        'hardwareId': hardwareId,
        'businessDeviceId': businessDeviceId,
        'deviceId': deviceId,
        'activated': activated,
        'sessionId': testSessionId ?? sessionId,
        'attempted': attempted,
        'succeeded': succeeded,
        'failed': failed,
        'skipped': skipped,
        'inFlight': inFlight,
        'averageLatencyMs': averageLatencyMs,
        'maxLatencyMs': maxLatencyMs,
        'lastError': lastError,
      };

  Map<String, dynamic> toJson() => {
        'hardwareId': hardwareId,
        'businessDeviceId': businessDeviceId,
        'deviceId': deviceId,
        'activated': activated,
      };
}

class ApiResult {
  const ApiResult(
    this.success,
    this.statusCode,
    this.message, {
    this.data,
    this.errorCode = '',
  });

  factory ApiResult.fromResponse(http.Response response) {
    Map<String, dynamic>? body;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {}
    final apiSuccess = body?['Success'] == true || body?['success'] == true;
    return ApiResult(
      response.statusCode >= 200 && response.statusCode < 300 && apiSuccess,
      response.statusCode,
      '${body?['Message'] ?? body?['message'] ?? response.body}',
      data: body,
      errorCode: '${body?['Code'] ?? body?['code'] ?? ''}',
    );
  }

  final bool success;
  final int statusCode;
  final String message;
  final Map<String, dynamic>? data;
  final String errorCode;
}

Future<void> runConcurrent<T>(
  List<T> items,
  int concurrency,
  Future<void> Function(T item) action,
) async {
  if (items.isEmpty) return;
  var next = 0;
  Future<void> worker() async {
    while (next < items.length) {
      final index = next++;
      await action(items[index]);
    }
  }

  await Future.wait(
      List.generate(min(concurrency, items.length), (_) => worker()));
}

List<int> buildBatchFrame(Random random) {
  final integerValue = 1000 + random.nextInt(89000);
  final digits =
      integerValue.toString().padLeft(5, '0').split('').map(int.parse).toList();
  final frame = <int>[0x10, 0x08, 0x11, 0x12, ...digits, 0x02];
  final checksum =
      frame.sublist(1, 10).fold<int>(0, (sum, value) => sum + value) & 0xff;
  return [...frame, checksum];
}

String signBatchPayload(String secret, String timestamp, List<int> payload) {
  final bytes = <int>[...utf8.encode(timestamp), 0x2e, ...payload];
  return Hmac(sha256, utf8.encode(secret)).convert(bytes).toString();
}

String hexBytes(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

class _BatchPanel extends StatelessWidget {
  const _BatchPanel({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0xffd7dee8)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        width: 126,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: (color ?? Theme.of(context).colorScheme.primary)
              .withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 2),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700, color: color),
            ),
          ],
        ),
      );
}
