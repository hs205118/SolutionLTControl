import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'batch_test_tab.dart';

void main() {
  runApp(const RelaySimulatorApp());
}

class RelaySimulatorApp extends StatelessWidget {
  const RelaySimulatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '中转设备模拟器',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff2563eb)),
        scaffoldBackgroundColor: const Color(0xfff6f8fb),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(8))),
          isDense: true,
        ),
      ),
      home: const RelaySimulatorPage(),
    );
  }
}

class RelaySimulatorPage extends StatefulWidget {
  const RelaySimulatorPage({super.key});

  @override
  State<RelaySimulatorPage> createState() => _RelaySimulatorPageState();
}

class _RelaySimulatorPageState extends State<RelaySimulatorPage> {
  static const _prefsKey = 'relay_simulator_state_v2';
  static const _defaultServer = 'https://meterhelper.cn';
  static const _defaultSecret = 'LTControlRelaySecret2026';

  final _serverController = TextEditingController(text: _defaultServer);
  final _secretController = TextEditingController(text: _defaultSecret);
  final List<RelayDeviceConfig> _devices = [];
  final List<String> _logs = [];
  final Random _random = Random();

  bool _loading = true;
  bool _saving = false;
  Timer? _saveDebounce;

  @override
  void initState() {
    super.initState();
    _loadState();
    _serverController.addListener(_scheduleSave);
    _secretController.addListener(_scheduleSave);
  }

  @override
  void dispose() {
    for (final device in _devices) {
      device.dispose();
    }
    _serverController.dispose();
    _secretController.dispose();
    _saveDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final server = (data['serverUrl'] as String?)?.trim();
        final secret = data['secret'] as String?;
        _serverController.text =
            server?.isNotEmpty == true ? server! : _defaultServer;
        _secretController.text =
            secret?.isNotEmpty == true ? secret! : _defaultSecret;
        _devices.addAll(
          (data['devices'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .map(RelayDeviceConfig.fromJson),
        );
      } catch (_) {
        _appendLog('配置读取失败，已使用默认配置。');
      }
    }
    if (_devices.isEmpty) {
      _devices.add(RelayDeviceConfig(hardwareId: 'AIR780EP_HANSEN_001'));
    }
    setState(() => _loading = false);
  }

  Future<void> _saveState() async {
    if (_saving) return;
    _saving = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'serverUrl': _serverController.text.trim(),
        'secret': _secretController.text,
        'devices': _devices.map((e) => e.toJson()).toList(),
      }),
    );
    _saving = false;
  }

  void _scheduleSave() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), _saveState);
  }

  void _appendLog(String message) {
    final now = DateTime.now();
    final stamp =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    setState(() {
      _logs.insert(0, '[$stamp] $message');
      if (_logs.length > 100) _logs.removeLast();
    });
  }

  void _refreshUi() {
    if (mounted) {
      setState(() {});
    }
  }

  bool _isSuccessResponse(http.Response response) {
    if (response.statusCode != 200) {
      return false;
    }
    try {
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic>) {
        return data['Success'] == true || data['success'] == true;
      }
    } catch (_) {
      return response.body.contains('"Success":true') ||
          response.body.contains('"success":true');
    }
    return false;
  }

  void _addDevice() {
    final next = _devices.length + 1;
    setState(() {
      _devices.add(RelayDeviceConfig(
          hardwareId: 'AIR780EP_TEST_${next.toString().padLeft(3, '0')}'));
    });
    _scheduleSave();
  }

  void _removeDevice(RelayDeviceConfig device) {
    device.stop();
    setState(() => _devices.remove(device));
    device.dispose();
    _scheduleSave();
  }

  Future<void> _sendOnce(RelayDeviceConfig device) async {
    if (device.sending) {
      return;
    }
    final serverUrl =
        _serverController.text.trim().replaceFirst(RegExp(r'/+$'), '');
    final secret = _secretController.text;
    final hardwareId = device.hardwareIdController.text.trim();
    if (serverUrl.isEmpty || hardwareId.isEmpty || secret.isEmpty) {
      _appendLog('发送失败：服务器地址、硬件 ID、共享密钥不能为空。');
      return;
    }

    final frame = device.nextFrame(_random);
    final payloadHex = toHex(frame);
    final timestamp =
        '${DateTime.now().toUtc().toIso8601String().split('.').first}Z';
    final signature = signPayload(secret, timestamp, frame);

    device.lastPayload = payloadHex;
    device.lastMessage = '发送中...';
    device.sending = true;
    _refreshUi();

    try {
      final response = await http
          .post(
            Uri.parse('$serverUrl/api/relayIngest/upload'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'HardwareId': hardwareId,
              'PayloadHex': payloadHex,
              'Timestamp': timestamp,
              'Signature': signature,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final ok = _isSuccessResponse(response);
      if (ok) {
        device.sent++;
        device.lastMessage = '成功 ${response.statusCode}';
        _appendLog(
            '$hardwareId 上传成功 value=${device.displayValue} payload=$payloadHex');
      } else {
        device.errors++;
        device.lastMessage = '失败 ${response.statusCode}';
        _appendLog(
            '$hardwareId 上传失败 HTTP ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      device.errors++;
      device.lastMessage = '异常';
      _appendLog('$hardwareId 上传异常：$e');
    } finally {
      device.sending = false;
      _refreshUi();
    }
    _scheduleSave();
  }

  void _toggleAuto(RelayDeviceConfig device) {
    if (device.running) {
      device.stop();
      _appendLog('${device.hardwareIdController.text.trim()} 停止自动发送。');
      setState(() {});
      return;
    }
    device.running = true;
    device.timer =
        Timer.periodic(Duration(milliseconds: device.intervalMs), (_) {
      _sendOnce(device);
    });
    _sendOnce(device);
    _appendLog(
        '${device.hardwareIdController.text.trim()} 开始自动发送，间隔 ${device.intervalSeconds.toStringAsFixed(1)} 秒。');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('中转设备模拟器'),
          actions: [
            IconButton(
              tooltip: '保存配置',
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await _saveState();
                if (mounted) {
                  messenger
                      .showSnackBar(const SnackBar(content: Text('配置已保存')));
                }
              },
              icon: const Icon(Icons.save_outlined),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.http), text: 'HTTP 中转'),
              Tab(icon: Icon(Icons.cable), text: 'TCP 中转'),
              Tab(icon: Icon(Icons.speed), text: '批量测试'),
            ],
          ),
        ),
        floatingActionButton: _HttpTabFloatingButton(onPressed: _addDevice),
        body: TabBarView(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _ServerPanel(
                      serverController: _serverController,
                      secretController: _secretController,
                      onChanged: _scheduleSave,
                    ),
                    const SizedBox(height: 12),
                    _DeviceGrid(
                      devices: _devices,
                      wide: wide,
                      onChanged: () {
                        setState(() {});
                        _scheduleSave();
                      },
                      onSendOnce: _sendOnce,
                      onToggleAuto: _toggleAuto,
                      onRemove: _removeDevice,
                    ),
                    const SizedBox(height: 12),
                    _LogPanel(logs: _logs),
                    const SizedBox(height: 96),
                  ],
                );
              },
            ),
            TcpRelayTab(),
            BatchTestTab(
              serverController: _serverController,
              secretController: _secretController,
            ),
          ],
        ),
      ),
    );
  }
}

class _HttpTabFloatingButton extends StatefulWidget {
  const _HttpTabFloatingButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_HttpTabFloatingButton> createState() => _HttpTabFloatingButtonState();
}

class _HttpTabFloatingButtonState extends State<_HttpTabFloatingButton> {
  TabController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = DefaultTabController.of(context);
    if (!identical(next, _controller)) {
      _controller?.removeListener(_handleTabChanged);
      _controller = next..addListener(_handleTabChanged);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_handleTabChanged);
    super.dispose();
  }

  void _handleTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_controller?.index != 0) return const SizedBox.shrink();
    return FloatingActionButton.extended(
      onPressed: widget.onPressed,
      icon: const Icon(Icons.add),
      label: const Text('添加硬件 ID'),
    );
  }
}

class _ServerPanel extends StatelessWidget {
  const _ServerPanel({
    required this.serverController,
    required this.secretController,
    required this.onChanged,
  });

  final TextEditingController serverController;
  final TextEditingController secretController;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: '服务器配置',
      icon: Icons.cloud_outlined,
      child: Column(
        children: [
          TextField(
            controller: serverController,
            decoration: const InputDecoration(
                labelText: '服务器地址', prefixIcon: Icon(Icons.link)),
            keyboardType: TextInputType.url,
            onChanged: (_) => onChanged(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: secretController,
            decoration: const InputDecoration(
                labelText: '共享密钥', prefixIcon: Icon(Icons.key_outlined)),
            obscureText: true,
            onChanged: (_) => onChanged(),
          ),
        ],
      ),
    );
  }
}

class _DeviceGrid extends StatelessWidget {
  const _DeviceGrid({
    required this.devices,
    required this.wide,
    required this.onChanged,
    required this.onSendOnce,
    required this.onToggleAuto,
    required this.onRemove,
  });

  final List<RelayDeviceConfig> devices;
  final bool wide;
  final VoidCallback onChanged;
  final Future<void> Function(RelayDeviceConfig device) onSendOnce;
  final void Function(RelayDeviceConfig device) onToggleAuto;
  final void Function(RelayDeviceConfig device) onRemove;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: devices.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: wide ? 2 : 1,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: 568,
      ),
      itemBuilder: (context, index) {
        return _DeviceCard(
          key: ValueKey(devices[index].id),
          device: devices[index],
          index: index,
          onChanged: onChanged,
          onSendOnce: onSendOnce,
          onToggleAuto: onToggleAuto,
          onRemove: devices.length > 1 ? onRemove : null,
        );
      },
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    super.key,
    required this.device,
    required this.index,
    required this.onChanged,
    required this.onSendOnce,
    required this.onToggleAuto,
    required this.onRemove,
  });

  final RelayDeviceConfig device;
  final int index;
  final VoidCallback onChanged;
  final Future<void> Function(RelayDeviceConfig device) onSendOnce;
  final void Function(RelayDeviceConfig device) onToggleAuto;
  final void Function(RelayDeviceConfig device)? onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
            color: device.running ? Colors.green : const Color(0xffd7dee8)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(device.running ? Icons.play_circle : Icons.memory,
                    color: device.running ? Colors.green : Colors.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '硬件配置 ${index + 1}',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: '删除',
                    onPressed: () => onRemove!(device),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: device.hardwareIdController,
              decoration: const InputDecoration(
                  labelText: '硬件 ID', prefixIcon: Icon(Icons.badge_outlined)),
              onChanged: (_) => onChanged(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    label: '设备类型码',
                    value: device.deviceCode,
                    min: 0,
                    max: 255,
                    onChanged: (v) {
                      device.deviceCode = v;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _NumberField(
                    label: '单位码',
                    value: device.unitCode,
                    min: 0,
                    max: 255,
                    onChanged: (v) {
                      device.unitCode = v;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _NumberField(
                    label: '数值(整数)',
                    value: device.integerValue,
                    min: 0,
                    max: 99999,
                    onChanged: (v) {
                      device.integerValue = v;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _NumberField(
                    label: '小数位',
                    value: device.decimalPlaces,
                    min: 0,
                    max: 4,
                    onChanged: (v) {
                      device.decimalPlaces = v;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('负值'),
                    value: device.negative,
                    onChanged: (v) {
                      device.negative = v ?? false;
                      onChanged();
                    },
                  ),
                ),
                Expanded(
                  child: CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('随机数值'),
                    value: device.randomValue,
                    onChanged: (v) {
                      device.randomValue = v ?? false;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    min: 0.5,
                    max: 60,
                    divisions: 119,
                    value: device.intervalSeconds.clamp(0.5, 60),
                    onChanged: (v) {
                      device.intervalSeconds =
                          double.parse(v.toStringAsFixed(1));
                      if (device.running) {
                        device.stop();
                        onToggleAuto(device);
                      }
                      onChanged();
                    },
                  ),
                ),
                SizedBox(
                    width: 78,
                    child:
                        Text('${device.intervalSeconds.toStringAsFixed(1)} 秒')),
              ],
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xff0f172a),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    device.previewHex,
                    style: const TextStyle(
                        color: Color(0xffa5f3fc),
                        fontFamily: 'monospace',
                        fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '值=${device.displayValue}  已发=${device.sent}  错误=${device.errors}',
                    style:
                        const TextStyle(color: Color(0xffcbd5e1), fontSize: 12),
                  ),
                  if (device.lastPayload.isNotEmpty)
                    Text(
                      '最后发送: ${device.lastPayload}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Color(0xff94a3b8), fontSize: 12),
                    ),
                ],
              ),
            ),
            const Spacer(),
            Text(
              device.lastMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: device.lastMessage.startsWith('失败') ||
                          device.lastMessage == '异常'
                      ? Colors.red
                      : Colors.grey.shade700),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: device.sending ? null : () => onSendOnce(device),
                    icon: const Icon(Icons.send),
                    label: Text(device.sending ? '发送中' : '发送一帧'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => onToggleAuto(device),
                    icon: Icon(device.running ? Icons.stop : Icons.play_arrow),
                    label: Text(device.running ? '停止' : '启动'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberField extends StatefulWidget {
  const _NumberField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toString());
  }

  @override
  void didUpdateWidget(covariant _NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value.toString() != _controller.text) {
      _controller.text = widget.value.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      decoration: InputDecoration(labelText: widget.label),
      keyboardType: TextInputType.number,
      onChanged: (text) {
        final parsed = int.tryParse(text);
        if (parsed == null) return;
        widget.onChanged(parsed.clamp(widget.min, widget.max));
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.icon, required this.child});

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0xffd7dee8)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.blue),
                const SizedBox(width: 8),
                Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _LogPanel extends StatelessWidget {
  const _LogPanel({required this.logs});

  final List<String> logs;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: '活动日志',
      icon: Icons.subject,
      child: SizedBox(
        height: 180,
        child: logs.isEmpty
            ? const Center(child: Text('暂无发送记录'))
            : ListView.separated(
                itemCount: logs.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: SelectableText(logs[index],
                      style: const TextStyle(fontSize: 12)),
                ),
              ),
      ),
    );
  }
}

class RelayDeviceConfig {
  RelayDeviceConfig({
    String? id,
    required String hardwareId,
    this.deviceCode = 1,
    this.unitCode = 1,
    this.integerValue = 2638,
    this.decimalPlaces = 2,
    this.negative = false,
    this.randomValue = false,
    this.intervalSeconds = 2,
    this.sent = 0,
    this.errors = 0,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        hardwareIdController = TextEditingController(text: hardwareId),
        randomBase = max(1, integerValue / pow(10, decimalPlaces));

  factory RelayDeviceConfig.fromJson(Map<String, dynamic> json) {
    return RelayDeviceConfig(
      id: json['id'] as String?,
      hardwareId: json['hardwareId'] as String? ?? '',
      deviceCode: json['deviceCode'] as int? ?? 1,
      unitCode: json['unitCode'] as int? ?? 1,
      integerValue: json['integerValue'] as int? ?? 2638,
      decimalPlaces: json['decimalPlaces'] as int? ?? 2,
      negative: json['negative'] as bool? ?? false,
      randomValue: json['randomValue'] as bool? ?? false,
      intervalSeconds: (json['intervalSeconds'] as num?)?.toDouble() ?? 2,
      sent: json['sent'] as int? ?? 0,
      errors: json['errors'] as int? ?? 0,
    );
  }

  final String id;
  final TextEditingController hardwareIdController;
  int deviceCode;
  int unitCode;
  int integerValue;
  int decimalPlaces;
  bool negative;
  bool randomValue;
  double intervalSeconds;
  int sent;
  int errors;
  String lastPayload = '';
  String lastMessage = '待发送';
  bool running = false;
  bool sending = false;
  Timer? timer;
  double randomBase;

  int get intervalMs => max(200, (intervalSeconds * 1000).round());

  String get displayValue {
    final sign = negative ? '-' : '';
    final divisor = pow(10, decimalPlaces).toDouble();
    final value = integerValue / divisor;
    return '$sign${value.toStringAsFixed(decimalPlaces)}';
  }

  String get previewHex {
    return prettyHex(buildFrame(
      deviceCode: deviceCode,
      unitCode: unitCode,
      integerValue: integerValue,
      decimalPlaces: decimalPlaces,
      negative: negative,
    ));
  }

  List<int> nextFrame(Random random) {
    if (randomValue) {
      final noise = random.nextDouble() < 0.05
          ? gaussian(random, 0, 0.10)
          : gaussian(random, 0, 0.025);
      randomBase = randomBase * (1 + noise);
      if (randomBase < 0.5 || randomBase > 999.99) {
        randomBase = 5 + random.nextDouble() * 25;
      }
      decimalPlaces = 2;
      integerValue = (randomBase * 100).round().clamp(1, 99999);
      negative = false;
    }
    return buildFrame(
      deviceCode: deviceCode,
      unitCode: unitCode,
      integerValue: integerValue,
      decimalPlaces: decimalPlaces,
      negative: negative,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'hardwareId': hardwareIdController.text.trim(),
      'deviceCode': deviceCode,
      'unitCode': unitCode,
      'integerValue': integerValue,
      'decimalPlaces': decimalPlaces,
      'negative': negative,
      'randomValue': randomValue,
      'intervalSeconds': intervalSeconds,
      'sent': sent,
      'errors': errors,
    };
  }

  void stop() {
    timer?.cancel();
    timer = null;
    running = false;
  }

  void dispose() {
    stop();
    hardwareIdController.dispose();
  }
}

// ── TCP 中转设备模拟器 ───────────────────────────────────────────────────────
// 修改时间：2026-06-16  修改原因：新增基于 TCP 的中转设备模拟，使用 IMEI 作为设备 ID

class TcpRelayTab extends StatefulWidget {
  const TcpRelayTab({super.key});

  @override
  State<TcpRelayTab> createState() => _TcpRelayTabState();
}

class _TcpRelayTabState extends State<TcpRelayTab> {
  static const _prefsKey = 'tcp_relay_sim_state_v1';
  static const _defaultHost = '127.0.0.1';
  static const _defaultPort = 5001;

  final _hostController = TextEditingController(text: _defaultHost);
  final _portController = TextEditingController(text: _defaultPort.toString());
  final List<TcpDeviceConfig> _devices = [];
  final List<String> _logs = [];
  final Random _random = Random();

  bool _loading = true;
  bool _saving = false;
  bool _normalizingHost = false;
  Timer? _saveDebounce;

  @override
  void initState() {
    super.initState();
    _loadState();
    _hostController.addListener(_handleTcpHostChanged);
    _portController.addListener(_scheduleSave);
  }

  @override
  void dispose() {
    for (final device in _devices) {
      device.dispose();
    }
    _hostController.dispose();
    _portController.dispose();
    _saveDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final savedHost = (data['host'] as String?)?.trim() ?? '';
        final normalizedHost = _normalizeTcpHost(savedHost);
        final inferredPort = _extractTcpPort(savedHost);
        final savedPort = data['port'] as int?;
        _hostController.text = normalizedHost.isNotEmpty
            ? normalizedHost
            : savedHost.isNotEmpty
                ? savedHost
                : _defaultHost;
        _portController.text =
            (inferredPort ?? savedPort ?? _defaultPort).toString();
        _devices.addAll(
          (data['devices'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .map(TcpDeviceConfig.fromJson),
        );
      } catch (_) {
        _appendLog('TCP 配置读取失败，已使用默认配置。');
      }
    }
    if (_devices.isEmpty) {
      _devices.add(TcpDeviceConfig(imei: '860123456789012'));
    }
    setState(() => _loading = false);
  }

  Future<void> _saveState() async {
    if (_saving) return;
    _saving = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'host': _normalizeTcpHost(_hostController.text),
        'port': int.tryParse(_portController.text.trim()) ?? _defaultPort,
        'devices': _devices.map((e) => e.toJson()).toList(),
      }),
    );
    _saving = false;
  }

  void _scheduleSave() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), _saveState);
  }

  void _handleTcpHostChanged() {
    if (_normalizingHost) return;
    _applyNormalizedTcpEndpoint();
    _scheduleSave();
  }

  void _appendLog(String message) {
    final now = DateTime.now();
    final stamp =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    setState(() {
      _logs.insert(0, '[$stamp] $message');
      if (_logs.length > 100) _logs.removeLast();
    });
  }

  void _refreshUi() {
    if (mounted) setState(() {});
  }

  String _normalizeTcpHost(String input) {
    var value = input.trim();
    if (value.isEmpty) return value;

    final parsed = Uri.tryParse(value);
    if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
      return parsed.host;
    }

    value = value.replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), '');
    final slashIndex = value.indexOf('/');
    if (slashIndex >= 0) {
      value = value.substring(0, slashIndex);
    }
    final atIndex = value.lastIndexOf('@');
    if (atIndex >= 0) {
      value = value.substring(atIndex + 1);
    }
    if (value.startsWith('[')) {
      final end = value.indexOf(']');
      if (end > 0) {
        return value.substring(1, end);
      }
    }
    final colonCount = ':'.allMatches(value).length;
    if (colonCount == 1) {
      value = value.split(':').first;
    }
    return value.trim();
  }

  int? _extractTcpPort(String input) {
    final value = input.trim();
    if (value.isEmpty) return null;

    final parsed = Uri.tryParse(value);
    if (parsed != null &&
        parsed.hasScheme &&
        parsed.hasPort &&
        parsed.port > 0 &&
        parsed.port <= 65535) {
      return parsed.port;
    }

    var hostPort =
        value.replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), '');
    final slashIndex = hostPort.indexOf('/');
    if (slashIndex >= 0) {
      hostPort = hostPort.substring(0, slashIndex);
    }
    final atIndex = hostPort.lastIndexOf('@');
    if (atIndex >= 0) {
      hostPort = hostPort.substring(atIndex + 1);
    }
    if (hostPort.startsWith('[')) {
      final end = hostPort.indexOf(']');
      if (end > 0 && hostPort.length > end + 2 && hostPort[end + 1] == ':') {
        final port = int.tryParse(hostPort.substring(end + 2));
        if (port != null && port > 0 && port <= 65535) return port;
      }
      return null;
    }
    if (':'.allMatches(hostPort).length == 1) {
      final port = int.tryParse(hostPort.split(':').last);
      if (port != null && port > 0 && port <= 65535) return port;
    }
    return null;
  }

  void _applyNormalizedTcpEndpoint() {
    final rawHost = _hostController.text;
    final normalizedHost = _normalizeTcpHost(rawHost);
    final inferredPort = _extractTcpPort(rawHost);
    if (normalizedHost.isEmpty ||
        (normalizedHost == rawHost.trim() && inferredPort == null)) {
      return;
    }

    _normalizingHost = true;
    try {
      if (normalizedHost != rawHost.trim()) {
        _hostController.value = TextEditingValue(
          text: normalizedHost,
          selection: TextSelection.collapsed(offset: normalizedHost.length),
        );
      }
      if (inferredPort != null) {
        _portController.text = inferredPort.toString();
      }
    } finally {
      _normalizingHost = false;
    }
  }

  void _addDevice() {
    final next = _devices.length + 1;
    setState(() {
      _devices.add(TcpDeviceConfig(
          imei: '8601234567890${next.toString().padLeft(2, '0')}'));
    });
    _scheduleSave();
  }

  void _removeDevice(TcpDeviceConfig device) {
    device.stop();
    setState(() => _devices.remove(device));
    device.dispose();
    _scheduleSave();
  }

  String _errorCodeName(List<int> bytes) {
    if (bytes.length < 2) return '未知错误';
    if (bytes[0] == 0xAA && bytes[1] == 0x01) return 'IMEI 未注册';
    if (bytes[0] == 0xAA && bytes[1] == 0x02) return 'IMEI 已注册但未激活';
    if (bytes[0] == 0xAA && bytes[1] == 0x03) return '设备尚未开始远程采集';
    if (bytes[0] == 0xAA && bytes[1] == 0xFF) return '其他错误(数据库写入失败等)';
    return '未知错误码: ${prettyHex(bytes)}';
  }

  Future<void> _sendOnce(TcpDeviceConfig device) async {
    if (device.sending) return;

    _applyNormalizedTcpEndpoint();
    final rawHost = _hostController.text.trim();
    final host = _normalizeTcpHost(rawHost);
    final portText = _portController.text.trim();
    final imei = device.imeiController.text.trim();
    if (host.isEmpty || portText.isEmpty || imei.isEmpty) {
      _appendLog('TCP 发送失败：服务器地址、端口、IMEI 不能为空。');
      return;
    }
    final port = int.tryParse(portText);
    if (port == null || port <= 0 || port > 65535) {
      _appendLog('TCP 发送失败：无效端口号。');
      return;
    }
    if (imei.length != 15 || int.tryParse(imei) == null) {
      _appendLog('TCP 发送失败：IMEI 必须是 15 位纯数字。');
      return;
    }

    final frame = device.nextFrame(_random);
    final payloadHex = prettyHex(frame);
    final imeiBytes = imei.codeUnits; // ASCII

    device.lastPayload = payloadHex;
    device.lastMessage = '发送中...';
    device.sending = true;
    _refreshUi();

    Socket? sock;
    try {
      if (host != rawHost) {
        _appendLog('TCP 地址已自动转换：$rawHost -> $host');
      }
      sock = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 10),
      );

      // 发送 11 字节帧 + 15 字节 IMEI
      sock.add([...frame, ...imeiBytes]);
      await sock.flush();

      // 尝试读取错误响应（2 字节）。只有连接保持正常且读取超时才代表成功；
      // EOF、RST 和其他读取异常说明服务端没有正常处理，不能伪装成成功。
      try {
        final response = await sock.first.timeout(const Duration(seconds: 5));
        if (response.isNotEmpty) {
          final errName = _errorCodeName(response.toList());
          device.errors++;
          device.lastMessage = '错误: $errName';
          _appendLog(
              'TCP $imei 返回错误: $errName (0x${toHex(response.toList())}) payload=$payloadHex');
        } else {
          throw const SocketException('服务端未返回数据即关闭连接');
        }
      } on TimeoutException {
        // 服务端在成功接收后按协议保持静默。
        device.sent++;
        device.lastMessage = '成功(无响应)';
        _appendLog(
            'TCP $imei 发送成功(无响应即成功) value=${device.displayValue} payload=$payloadHex');
      }
    } catch (e) {
      device.errors++;
      device.lastMessage = '连接失败';
      _appendLog('TCP $imei 连接失败：$e');
    } finally {
      try {
        sock?.destroy();
      } catch (_) {}
      device.sending = false;
      _refreshUi();
    }
    _scheduleSave();
  }

  void _toggleAuto(TcpDeviceConfig device) {
    if (device.running) {
      device.stop();
      _appendLog('TCP ${device.imeiController.text.trim()} 停止自动发送。');
      setState(() {});
      return;
    }
    device.running = true;
    device.timer =
        Timer.periodic(Duration(milliseconds: device.intervalMs), (_) {
      _sendOnce(device);
    });
    _sendOnce(device);
    _appendLog(
        'TCP ${device.imeiController.text.trim()} 开始自动发送，间隔 ${device.intervalSeconds.toStringAsFixed(1)} 秒。');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _TcpServerPanel(
              hostController: _hostController,
              portController: _portController,
              onChanged: _scheduleSave,
              onAddDevice: _addDevice,
            ),
            const SizedBox(height: 12),
            _TcpDeviceGrid(
              devices: _devices,
              wide: wide,
              onChanged: () {
                setState(() {});
                _scheduleSave();
              },
              onSendOnce: _sendOnce,
              onToggleAuto: _toggleAuto,
              onRemove: _removeDevice,
            ),
            const SizedBox(height: 12),
            _LogPanel(logs: _logs),
            const SizedBox(height: 96),
          ],
        );
      },
    );
  }
}

// ── TCP 服务器配置面板 ────────────────────────────────────────────────────────

class _TcpServerPanel extends StatelessWidget {
  const _TcpServerPanel({
    required this.hostController,
    required this.portController,
    required this.onChanged,
    required this.onAddDevice,
  });

  final TextEditingController hostController;
  final TextEditingController portController;
  final VoidCallback onChanged;
  final VoidCallback onAddDevice;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'TCP 服务器配置 (无共享密钥)',
      icon: Icons.dns_outlined,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: hostController,
                  decoration: const InputDecoration(
                      labelText: '服务器 IP/域名', prefixIcon: Icon(Icons.computer)),
                  keyboardType: TextInputType.url,
                  onChanged: (_) => onChanged(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: portController,
                  decoration: const InputDecoration(
                      labelText: '端口', prefixIcon: Icon(Icons.numbers)),
                  keyboardType: TextInputType.number,
                  onChanged: (_) => onChanged(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onAddDevice,
              icon: const Icon(Icons.add),
              label: const Text('添加 TCP 设备'),
            ),
          ),
        ],
      ),
    );
  }
}

// ── TCP 设备网格 ──────────────────────────────────────────────────────────────

class _TcpDeviceGrid extends StatelessWidget {
  const _TcpDeviceGrid({
    required this.devices,
    required this.wide,
    required this.onChanged,
    required this.onSendOnce,
    required this.onToggleAuto,
    required this.onRemove,
  });

  final List<TcpDeviceConfig> devices;
  final bool wide;
  final VoidCallback onChanged;
  final Future<void> Function(TcpDeviceConfig device) onSendOnce;
  final void Function(TcpDeviceConfig device) onToggleAuto;
  final void Function(TcpDeviceConfig device) onRemove;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: devices.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: wide ? 2 : 1,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: 568,
      ),
      itemBuilder: (context, index) {
        return _TcpDeviceCard(
          key: ValueKey(devices[index].id),
          device: devices[index],
          index: index,
          onChanged: onChanged,
          onSendOnce: onSendOnce,
          onToggleAuto: onToggleAuto,
          onRemove: devices.length > 1 ? onRemove : null,
        );
      },
    );
  }
}

// ── TCP 设备卡片 ──────────────────────────────────────────────────────────────

class _TcpDeviceCard extends StatelessWidget {
  const _TcpDeviceCard({
    super.key,
    required this.device,
    required this.index,
    required this.onChanged,
    required this.onSendOnce,
    required this.onToggleAuto,
    required this.onRemove,
  });

  final TcpDeviceConfig device;
  final int index;
  final VoidCallback onChanged;
  final Future<void> Function(TcpDeviceConfig device) onSendOnce;
  final void Function(TcpDeviceConfig device) onToggleAuto;
  final void Function(TcpDeviceConfig device)? onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
            color: device.running ? Colors.green : const Color(0xffd7dee8)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(device.running ? Icons.play_circle : Icons.sim_card,
                    color: device.running ? Colors.green : Colors.orange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'TCP 设备 ${index + 1}',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: '删除',
                    onPressed: () => onRemove!(device),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: device.imeiController,
              decoration: const InputDecoration(
                  labelText: 'IMEI (15位数字)',
                  prefixIcon: Icon(Icons.phone_android)),
              keyboardType: TextInputType.number,
              maxLength: 15,
              onChanged: (_) => onChanged(),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    label: '设备类型码',
                    value: device.deviceCode,
                    min: 0,
                    max: 255,
                    onChanged: (v) {
                      device.deviceCode = v;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _NumberField(
                    label: '单位码',
                    value: device.unitCode,
                    min: 0,
                    max: 255,
                    onChanged: (v) {
                      device.unitCode = v;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _NumberField(
                    label: '数值(整数)',
                    value: device.integerValue,
                    min: 0,
                    max: 99999,
                    onChanged: (v) {
                      device.integerValue = v;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _NumberField(
                    label: '小数位',
                    value: device.decimalPlaces,
                    min: 0,
                    max: 4,
                    onChanged: (v) {
                      device.decimalPlaces = v;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('负值'),
                    value: device.negative,
                    onChanged: (v) {
                      device.negative = v ?? false;
                      onChanged();
                    },
                  ),
                ),
                Expanded(
                  child: CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('随机数值'),
                    value: device.randomValue,
                    onChanged: (v) {
                      device.randomValue = v ?? false;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    min: 0.5,
                    max: 60,
                    divisions: 119,
                    value: device.intervalSeconds.clamp(0.5, 60),
                    onChanged: (v) {
                      device.intervalSeconds =
                          double.parse(v.toStringAsFixed(1));
                      if (device.running) {
                        device.stop();
                        onToggleAuto(device);
                      }
                      onChanged();
                    },
                  ),
                ),
                SizedBox(
                    width: 78,
                    child:
                        Text('${device.intervalSeconds.toStringAsFixed(1)} 秒')),
              ],
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xff0f172a),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    '${device.previewHex} - ${device.imeiController.text}',
                    style: const TextStyle(
                        color: Color(0xffa5f3fc),
                        fontFamily: 'monospace',
                        fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '值=${device.displayValue}  已发=${device.sent}  错误=${device.errors}',
                    style:
                        const TextStyle(color: Color(0xffcbd5e1), fontSize: 12),
                  ),
                  if (device.lastPayload.isNotEmpty)
                    Text(
                      '最后发送: ${device.lastPayload}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Color(0xff94a3b8), fontSize: 12),
                    ),
                ],
              ),
            ),
            const Spacer(),
            Text(
              device.lastMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: device.lastMessage.startsWith('错误') ||
                          device.lastMessage == '连接失败'
                      ? Colors.red
                      : Colors.grey.shade700),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: device.sending ? null : () => onSendOnce(device),
                    icon: const Icon(Icons.send),
                    label: Text(device.sending ? '发送中' : '发送一帧'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => onToggleAuto(device),
                    icon: Icon(device.running ? Icons.stop : Icons.play_arrow),
                    label: Text(device.running ? '停止' : '启动'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── TCP 设备配置数据类 ────────────────────────────────────────────────────────

class TcpDeviceConfig {
  TcpDeviceConfig({
    String? id,
    required String imei,
    this.deviceCode = 1,
    this.unitCode = 1,
    this.integerValue = 2638,
    this.decimalPlaces = 2,
    this.negative = false,
    this.randomValue = false,
    this.intervalSeconds = 2,
    this.sent = 0,
    this.errors = 0,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        imeiController = TextEditingController(text: imei),
        randomBase = max(1, integerValue / pow(10, decimalPlaces));

  factory TcpDeviceConfig.fromJson(Map<String, dynamic> json) {
    return TcpDeviceConfig(
      id: json['id'] as String?,
      imei: json['imei'] as String? ?? '',
      deviceCode: json['deviceCode'] as int? ?? 1,
      unitCode: json['unitCode'] as int? ?? 1,
      integerValue: json['integerValue'] as int? ?? 2638,
      decimalPlaces: json['decimalPlaces'] as int? ?? 2,
      negative: json['negative'] as bool? ?? false,
      randomValue: json['randomValue'] as bool? ?? false,
      intervalSeconds: (json['intervalSeconds'] as num?)?.toDouble() ?? 2,
      sent: json['sent'] as int? ?? 0,
      errors: json['errors'] as int? ?? 0,
    );
  }

  final String id;
  final TextEditingController imeiController;
  int deviceCode;
  int unitCode;
  int integerValue;
  int decimalPlaces;
  bool negative;
  bool randomValue;
  double intervalSeconds;
  int sent;
  int errors;
  String lastPayload = '';
  String lastMessage = '待发送';
  bool running = false;
  bool sending = false;
  Timer? timer;
  double randomBase;

  int get intervalMs => max(200, (intervalSeconds * 1000).round());

  String get displayValue {
    final sign = negative ? '-' : '';
    final divisor = pow(10, decimalPlaces).toDouble();
    final value = integerValue / divisor;
    return '$sign${value.toStringAsFixed(decimalPlaces)}';
  }

  String get previewHex {
    return prettyHex(buildFrame(
      deviceCode: deviceCode,
      unitCode: unitCode,
      integerValue: integerValue,
      decimalPlaces: decimalPlaces,
      negative: negative,
    ));
  }

  List<int> nextFrame(Random random) {
    if (randomValue) {
      final noise = random.nextDouble() < 0.05
          ? gaussian(random, 0, 0.10)
          : gaussian(random, 0, 0.025);
      randomBase = randomBase * (1 + noise);
      if (randomBase < 0.5 || randomBase > 999.99) {
        randomBase = 5 + random.nextDouble() * 25;
      }
      decimalPlaces = 2;
      integerValue = (randomBase * 100).round().clamp(1, 99999);
      negative = false;
    }
    return buildFrame(
      deviceCode: deviceCode,
      unitCode: unitCode,
      integerValue: integerValue,
      decimalPlaces: decimalPlaces,
      negative: negative,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'imei': imeiController.text.trim(),
      'deviceCode': deviceCode,
      'unitCode': unitCode,
      'integerValue': integerValue,
      'decimalPlaces': decimalPlaces,
      'negative': negative,
      'randomValue': randomValue,
      'intervalSeconds': intervalSeconds,
      'sent': sent,
      'errors': errors,
    };
  }

  void stop() {
    timer?.cancel();
    timer = null;
    running = false;
  }

  void dispose() {
    stop();
    imeiController.dispose();
  }
}

List<int> buildFrame({
  required int deviceCode,
  required int unitCode,
  required int integerValue,
  required int decimalPlaces,
  required bool negative,
}) {
  final value = integerValue.clamp(0, 99999);
  final digits =
      value.toString().padLeft(5, '0').split('').map(int.parse).toList();
  final flag = decimalPlaces.clamp(0, 4) + (negative ? 5 : 0);
  final frame = <int>[
    0x10,
    0x08,
    deviceCode & 0xff,
    unitCode & 0xff,
    ...digits,
    flag
  ];
  final checksum =
      frame.sublist(1, 10).fold<int>(0, (sum, item) => sum + item) & 0xff;
  return [...frame, checksum];
}

String signPayload(String secret, String timestamp, List<int> payload) {
  final bytes = <int>[...utf8.encode(timestamp), '.'.codeUnitAt(0), ...payload];
  return Hmac(sha256, utf8.encode(secret)).convert(bytes).toString();
}

String toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

String prettyHex(List<int> bytes) => bytes
    .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
    .join(' ');

double gaussian(Random random, double mean, double stdDev) {
  final u1 = max(random.nextDouble(), 0.000001);
  final u2 = random.nextDouble();
  final z0 = sqrt(-2 * log(u1)) * cos(2 * pi * u2);
  return mean + z0 * stdDev;
}
