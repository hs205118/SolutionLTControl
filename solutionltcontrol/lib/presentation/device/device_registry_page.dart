import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/services/api/device_registry_api.dart';
import 'package:solutionltcontrol/services/device/device_registry_cache_service.dart';

class DeviceRegistryPage extends StatefulWidget {
  const DeviceRegistryPage({super.key});

  @override
  State<DeviceRegistryPage> createState() => _DeviceRegistryPageState();
}

class _DeviceRegistryPageState extends State<DeviceRegistryPage> {
  final DeviceRegistryApi _api = GetIt.I<DeviceRegistryApi>();
  /*
  //20260526: 999999999999999
//暂时先屏蔽这个功能发布版本后再启用
  final DeviceRegistryCacheService _cache =
      GetIt.I<DeviceRegistryCacheService>();
      */
  final TextEditingController _manualNameCtrl = TextEditingController();
  final TextEditingController _relayHardwareCtrl = TextEditingController();

  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _devices = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

/*
//20260526: 999999999999999
//暂时先屏蔽这个功能发布版本后再启用
//暂时用的下面的版本
  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final devices = await _cache.refreshFromServer();
      if (!mounted) return;
      setState(() => _devices = devices);
    } catch (e) {
      try {
        final cached = await _cache.loadCached();
        if (mounted && cached.isNotEmpty) {
          setState(() {
            _devices = cached;
            _error = '服务器拉取失败，显示本地缓存: $e';
          });
          return;
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }
  */
  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final devices = await _api.getMyDevices();
      if (!mounted) return;
      setState(() => _devices = devices);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _createManual() async {
    final name = _manualNameCtrl.text.trim();
    if (name.isEmpty) {
      _showSnack('请输入手动设备名称');
      return;
    }
    try {
      await _api.createManualDevice(name);
      _manualNameCtrl.clear();
      _showSnack('手动设备创建成功');
      await _reload();
    } catch (e) {
      _showSnack('创建失败: $e');
    }
  }

  Future<void> _bindRelay() async {
    final hardwareId = _relayHardwareCtrl.text.trim();
    if (hardwareId.isEmpty) {
      _showSnack('请输入中转设备硬件ID');
      return;
    }
    try {
      await _api.bindRelayDevice(hardwareId);
      _relayHardwareCtrl.clear();
      _showSnack('中转设备绑定成功');
      await _reload();
    } catch (e) {
      _showSnack('绑定失败: $e');
    }
  }

  void _showSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设备台账')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _manualNameCtrl,
                    decoration: const InputDecoration(
                      labelText: '手动设备名称',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                    onPressed: _createManual, child: const Text('创建')),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _relayHardwareCtrl,
                    decoration: const InputDecoration(
                      labelText: '中转硬件ID',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _bindRelay, child: const Text('绑定')),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _reload,
                child: ListView.separated(
                  itemCount: _devices.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = _devices[index];
                    return ListTile(
                      title: Text(item['Name']?.toString() ?? '-'),
                      subtitle: Text(
                        'ID: ${item['BusinessDeviceId'] ?? '-'}\n'
                        '类型: ${item['SourceType'] ?? '-'}'
                        '${item['HardwareId'] != null ? '\n硬件ID: ${item['HardwareId']}' : ''}',
                      ),
                      isThreeLine: true,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
