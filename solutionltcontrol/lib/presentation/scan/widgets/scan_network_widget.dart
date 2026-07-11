import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

class ScanNetworkWidget extends StatefulWidget {
  final MultiCommManager multi;

  const ScanNetworkWidget({super.key, required this.multi});

  @override
  State<ScanNetworkWidget> createState() => _ScanNetworkWidgetState();
}

class _ScanNetworkWidgetState extends State<ScanNetworkWidget> {
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _portController = TextEditingController();
  bool _isConnecting = false;
  List<GenericCommManager> _networkDevices = [];

  @override
  void initState() {
    super.initState();
    _refreshNetworkDevices();
  }

  // 刷新网络设备列表
  Future<void> _refreshNetworkDevices() async {
    final managers = widget.multi.getManager(
      DeviceType.socketClient,
      CommStatus.connected,
    );
    debugPrint("网络设备：${_networkDevices.length}");
    setState(() {
      _networkDevices = managers
          .whereType<GenericCommManager>() // 更安全
          .toList();
      debugPrint("网络设备：${_networkDevices.length}");
    });
  }

  Future<void> _connect() async {
    final lang = context.read<DownloadLanguageProvider>();
    final ip = _ipController.text.trim();
    final portStr = _portController.text.trim();

    if (ip.isEmpty || portStr.isEmpty) {
      _showMessage(lang.translate('scan_network.please_enter_ip_port'));
      return;
    }

    final port = int.tryParse(portStr);
    if (port == null) {
      _showMessage(lang.translate('scan_network.port_must_be_number'));
      return;
    }

    setState(() {
      _isConnecting = true;
    });

    try {
      final newManager = GenericCommManager(
          type: DeviceType.socketClient,
          deviceId: ip,
          config: {'host': ip, 'port': port},
          showName: ip);

      bool bSuccess = await widget.multi.addManager(newManager);
      if (bSuccess == false) {
        _showMessage(lang.translate('scan_network.connection_failed'));
      } else {
        _showMessage(lang
            .translate('scan_network.connection_success')
            .replaceAll('{host}', '$ip:$port'));
        _ipController.clear();
        _portController.clear();
        _refreshNetworkDevices();
      }
    } catch (e) {
      _showMessage(lang.translate(
        'scan_network.connection_failed_msg',
        {'error': e},
      ));
    } finally {
      setState(() {
        _isConnecting = false;
      });
    }
  }

  Future<void> _disconnect(GenericCommManager manager) async {
    final lang = context.read<DownloadLanguageProvider>();
    try {
      //await widget.multi.removeManager(manager);
      _showMessage(lang.translate('scan_network.disconnected_ok'));
      _refreshNetworkDevices();
    } catch (e) {
      _showMessage(lang.translate(
        'scan_network.disconnect_failed_msg',
        {'error': e},
      ));
    }
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _getDeviceDisplayName(GenericCommManager manager) {
    return "127.0.0.1:8888";
    //final config = manager._config;
    //final ip = config['ip'] ?? '未知IP';
    //final port = config['port'] ?? '未知端口';
    //return '$ip:$port';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();

    return Scaffold(
      appBar: AppBar(
          title: Text(lang.translate('scan_network.network_connection'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // 连接表单
            TextField(
              controller: _ipController,
              enabled: !_isConnecting,
              decoration: InputDecoration(
                labelText: lang.translate('scan_network.ip_address'),
                border: const OutlineInputBorder(),
                hintText: lang.translate('scan_network.ip_hint'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _portController,
              enabled: !_isConnecting,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: lang.translate('scan_network.port'),
                border: const OutlineInputBorder(),
                hintText: lang.translate('scan_network.port_hint'),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isConnecting ? null : _connect,
                child: _isConnecting
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          Text(lang.translate('scan_network.connecting')),
                        ],
                      )
                    : Text(lang.translate('scan_network.connect')),
              ),
            ),

            const SizedBox(height: 24),
            const Divider(),

            // 已连接设备列表
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  lang.translate('scan_network.connected_network_devices'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _refreshNetworkDevices,
                  tooltip: lang.translate('scan.refresh_list'),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Expanded(
              child: _networkDevices.isEmpty
                  ? Center(
                      child: Text(
                        lang.translate(
                            'scan_network.no_connected_network_devices'),
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 16,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _networkDevices.length,
                      itemBuilder: (context, index) {
                        final device = _networkDevices[index];
                        return Card(
                          child: ListTile(
                            leading: const Icon(
                              Icons.router,
                              color: Colors.green,
                            ),
                            title: Text(_getDeviceDisplayName(device)),
                            subtitle: Text(
                              '${lang.translate('common.status')}: '
                              '${lang.translate('common.connected')}',
                              style: const TextStyle(
                                color: Colors.green,
                              ),
                            ),
                            trailing: ElevatedButton(
                              onPressed: () => _showDisconnectDialog(device),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                                foregroundColor: Colors.white,
                              ),
                              child:
                                  Text(lang.translate('mb.local.disconnect')),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDisconnectDialog(GenericCommManager manager) {
    final lang = context.read<DownloadLanguageProvider>();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('scan_network.confirm_disconnect_title')),
        content:
            Text(lang.translate('scan_network.confirm_disconnect_message', {
          'name': _getDeviceDisplayName(manager),
        })),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(lang.translate('common.cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _disconnect(manager);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text(lang.translate('mb.local.disconnect')),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
  }
}
