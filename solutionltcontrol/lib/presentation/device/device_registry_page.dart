import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/services/api/device_registry_api.dart';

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
    final lang = context.read<DownloadLanguageProvider>();
    final name = _manualNameCtrl.text.trim();
    if (name.isEmpty) {
      _showSnack(lang.translate('device_ledger.enter_manual_name'));
      return;
    }
    try {
      await _api.createManualDevice(name);
      _manualNameCtrl.clear();
      _showSnack(lang.translate('device_ledger.manual_created_activate_hint'));
      await _reload();
    } catch (e) {
      _showSnack(lang
          .translate('device_ledger.create_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _bindRelay() async {
    final lang = context.read<DownloadLanguageProvider>();
    final hardwareId = _relayHardwareCtrl.text.trim();
    if (hardwareId.isEmpty) {
      _showSnack(lang.translate('device_ledger.enter_relay_hardware_id'));
      return;
    }
    try {
      await _api.bindRelayDevice(hardwareId);
      _relayHardwareCtrl.clear();
      _showSnack(lang.translate('device_ledger.relay_bound_activate_hint'));
      await _reload();
    } catch (e) {
      _showSnack(lang
          .translate('device_ledger.bind_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  void _showSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(lang.translate('device_ledger.title'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _manualNameCtrl,
                    decoration: InputDecoration(
                      labelText:
                          lang.translate('device_ledger.manual_device_name'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                    onPressed: _createManual,
                    child: Text(lang.translate('device_ledger.create'))),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _relayHardwareCtrl,
                    decoration: InputDecoration(
                      labelText:
                          lang.translate('device_ledger.relay_hardware_id'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                    onPressed: _bindRelay,
                    child: Text(lang.translate('device_ledger.bind'))),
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
                        '${lang.translate('device_ledger.source_type', {
                              'type': item['SourceType'] ?? '-'
                            })}'
                        '${item['HardwareId'] != null ? '\n${lang.translate('device_ledger.hardware_id', {
                                'id': item['HardwareId']
                              })}' : ''}',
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
