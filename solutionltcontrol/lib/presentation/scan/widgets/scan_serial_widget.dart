// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/datasource_communication_windows_serial.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import 'package:solutionltcontrol/services/communication/generic_comm_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'scan_base_widget.dart';

class ScanSerialWidget extends ScanBaseWidget {
  const ScanSerialWidget({
    super.key,
    required super.multi,
    super.showConnectedDevices,
    super.managerUsage,
    this.onConnected,
    this.windowsSerialDeviceId,
  });

  final ValueChanged<ICommManager>? onConnected;
  final String? windowsSerialDeviceId;

  @override
  State<ScanSerialWidget> createState() => _ScanSerialWidgetState();
}

class _ScanSerialWidgetState extends ScanBaseWidgetState<ScanSerialWidget> {
  static const List<int> _baudRates = [
    1200,
    2400,
    4800,
    9600,
    19200,
    38400,
    57600,
    115200,
  ];
  static const List<int> _dataBits = [7, 8];
  static const List<int> _stopBits = [1, 2];
  static const List<String> _parities = ['none', 'odd', 'even'];
  static const _uuid = Uuid();
  static const _liteSerialIdsStorageKey =
      'lite_collection_windows_serial_device_ids';

  List<String> _ports = const [];
  String? _selectedPort;
  int _baudRate = 2400;
  int _selectedDataBits = 8;
  int _selectedStopBits = 1;
  String _parity = 'none';
  bool _loadingPorts = false;
  bool _connecting = false;

  @override
  DeviceType get deviceType => DeviceType.serial;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPorts());
  }

  Future<void> _loadPorts() async {
    if (!mounted) return;
    setState(() => _loadingPorts = true);
    try {
      final ports = await WindowsSerialPortApi.listPorts();
      if (!mounted) return;
      final activePorts = widget.multi
          .getManagerNotDisconnect()
          .where((manager) => manager.getDeviceType() == DeviceType.serial)
          .map(_serialPortNameForManager)
          .whereType<String>()
          .toSet();
      final visiblePorts =
          ports.where((p) => !activePorts.contains(p)).toList();
      setState(() {
        _ports = visiblePorts;
        if (_selectedPort == null || !_ports.contains(_selectedPort)) {
          _selectedPort = _ports.isNotEmpty ? _ports.first : null;
        }
      });
    } catch (e) {
      final lang = context.read<DownloadLanguageProvider>();
      showMessage('${lang.translate('serial.load_ports_failed')}$e');
    } finally {
      if (mounted) setState(() => _loadingPorts = false);
    }
  }

  @override
  Widget buildScanningWidget(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final userConfig = context.watch<UserConfigProvider>();
    final hasGlobalOperation = super.hasActiveOperation;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Row(
            children: [
              const Icon(Icons.usb, color: Colors.blueGrey),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  lang.translate('serial.connection'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: _loadingPorts || hasGlobalOperation
                    ? null
                    : () => unawaited(_loadPorts()),
                tooltip: lang.translate('scan.refresh_list'),
                icon: _loadingPorts
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _selectedPort,
            items: _ports
                .map(
                  (port) => DropdownMenuItem<String>(
                    value: port,
                    child: Text(port),
                  ),
                )
                .toList(),
            decoration: InputDecoration(
              labelText: lang.translate('serial.port'),
              border: const OutlineInputBorder(),
            ),
            onChanged: hasGlobalOperation
                ? null
                : (value) => setState(() => _selectedPort = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _baudRate,
            items: _baudRates
                .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                .toList(),
            decoration: InputDecoration(
              labelText: lang.translate('serial.baud_rate'),
              border: const OutlineInputBorder(),
            ),
            onChanged: hasGlobalOperation
                ? null
                : (value) => setState(() => _baudRate = value ?? 2400),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: _selectedDataBits,
                  items: _dataBits
                      .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                      .toList(),
                  decoration: InputDecoration(
                    labelText: lang.translate('serial.data_bits'),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: hasGlobalOperation
                      ? null
                      : (value) =>
                          setState(() => _selectedDataBits = value ?? 8),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _parity,
                  items: _parities
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text(lang.translate('serial.parity.$v')),
                        ),
                      )
                      .toList(),
                  decoration: InputDecoration(
                    labelText: lang.translate('serial.parity'),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: hasGlobalOperation
                      ? null
                      : (value) => setState(() => _parity = value ?? 'none'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: _selectedStopBits,
                  items: _stopBits
                      .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                      .toList(),
                  decoration: InputDecoration(
                    labelText: lang.translate('serial.stop_bits'),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: hasGlobalOperation
                      ? null
                      : (value) =>
                          setState(() => _selectedStopBits = value ?? 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: hasGlobalOperation || _connecting
                ? null
                : () => unawaited(_connect(userConfig)),
            icon: _connecting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.link),
            label: Text(
              _connecting
                  ? lang.translate('scan_network.connecting')
                  : lang.translate('serial.connect'),
            ),
          ),
          const SizedBox(height: 24),
          if (_ports.isEmpty && !_loadingPorts)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Column(
                  children: [
                    const Icon(Icons.usb_off, size: 56, color: Colors.grey),
                    const SizedBox(height: 12),
                    Text(
                      lang.translate('serial.no_ports'),
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _connect(UserConfigProvider userConfigProvider) async {
    final lang = context.read<DownloadLanguageProvider>();
    final portName = _selectedPort;
    if (portName == null || portName.trim().isEmpty) {
      showMessage(lang.translate('serial.select_port_first'));
      return;
    }

    final deviceQuantity = userConfigProvider.getDeviceQuantity();
    if (getConnectedDevicesQty() >= deviceQuantity) {
      showMessageBottom(
        '${lang.translate('ble.max_reached_prefix')} ($deviceQuantity) ${lang.translate('ble.max_reached_suffix')}',
      );
      return;
    }

    if (!acquireOperationLock(
      '${lang.translate('op.connecting_with_name')} $portName',
      token: portName,
      timeout: const Duration(seconds: 20),
    )) {
      return;
    }

    setState(() => _connecting = true);
    try {
      final manager = GenericCommManager(
        type: DeviceType.serial,
        deviceId: await _resolveDeviceId(portName),
        config: {
          'portName': portName,
          'baudRate': _baudRate,
          'dataBits': _selectedDataBits,
          'stopBits': _selectedStopBits,
          'parity': _parity,
        },
        showName: '$portName ($_baudRate)',
        usage: widget.managerUsage,
      );
      final success = await widget.multi.addManager(manager);
      if (success) {
        widget.onConnected?.call(manager);
        refreshConnectedDevices();
        await _loadPorts();
      } else {
        showMessage(lang.translate('serial.connect_failed'));
      }
    } catch (e) {
      showMessage('${lang.translate('serial.connect_failed')}: $e');
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
        releaseOperationLock(portName);
      }
    }
  }

  String? _serialPortNameForManager(ICommManager manager) {
    if (manager is GenericCommManager) {
      final portName = manager.getConfigValue('portName')?.toString().trim();
      if (portName != null && portName.isNotEmpty) return portName;
    }
    final deviceId = manager.getDeviceId().trim();
    return _looksLikeWindowsSerialPortName(deviceId) ? deviceId : null;
  }

  Future<String> _resolveDeviceId(String portName) async {
    final preferred = widget.windowsSerialDeviceId?.trim();
    if (preferred != null &&
        preferred.isNotEmpty &&
        !_looksLikeWindowsSerialPortName(preferred)) {
      return preferred;
    }

    if (widget.managerUsage == CommManagerUsage.liteCollection) {
      return _getOrCreateLiteSerialDeviceId(portName);
    }

    if (widget.managerUsage == CommManagerUsage.monitorBoardLocal) {
      return _newWindowsSerialDeviceId();
    }

    return portName;
  }

  Future<String> _getOrCreateLiteSerialDeviceId(String portName) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_liteSerialIdsStorageKey);
    final map = raw == null || raw.isEmpty
        ? <String, dynamic>{}
        : (jsonDecode(raw) as Map).cast<String, dynamic>();
    final key = portName.trim().toLowerCase();
    final existing = map[key]?.toString().trim();
    if (existing != null &&
        existing.isNotEmpty &&
        !_looksLikeWindowsSerialPortName(existing)) {
      return existing;
    }

    final next = _newWindowsSerialDeviceId();
    map[key] = next;
    await prefs.setString(_liteSerialIdsStorageKey, jsonEncode(map));
    return next;
  }

  String _newWindowsSerialDeviceId() => 'win-serial-${_uuid.v4()}';

  bool _looksLikeWindowsSerialPortName(String? value) {
    final text = (value ?? '').trim();
    return RegExp(r'^(COM\d+|\\\\\.\\COM\d+)$', caseSensitive: false)
        .hasMatch(text);
  }
}
