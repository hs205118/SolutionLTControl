using LTBLL.Models;
using LTBLL.Services;
using LTCore.Model;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Windows;

namespace LTBLL.Dashboard
{
  public class DashboardPanelModel : BaseModel
  {
    private readonly DashboardDeviceDbService _deviceDb = new();
    private readonly DeviceDataSyncService _syncService = new();
    private readonly DeviceRegistryService _registryService = new();
    // 修改时间：2026-05-28  修改原因：新增服务器 SSE 看板服务，用于实时显示服务器设备数据
    private readonly ServerDashboardService _serverService = new();
    private MainPanelModel? _mainPanel;
    private readonly HashSet<string> _userConnectedPorts = new(StringComparer.OrdinalIgnoreCase);
    private LocalDirectDeviceItemModel? _selectedDevice;
    private LocalDirectDeviceItemModel? _expandedDevice;
    private bool _isLeftPaneMaximized;
    private bool _isRightPaneMaximized;
    private string _serverStatusText = "未连接";

    public ObservableCollection<LocalDirectDeviceItemModel> Devices { get; } = new();
    public ObservableCollection<DashboardFeedRowModel> GlobalRecentItems { get; } = new();

    /// <summary>服务器实时设备列表（供"服务器数据"Tab 绑定）。</summary>
    public ObservableCollection<ServerDeviceItemModel> ServerDevices => _serverService.Devices;

    public string ServerStatusText
    {
      get => _serverStatusText;
      private set => SetProperty(ref _serverStatusText, value);
    }

    public bool IsServerConnected => _serverService.IsConnected;

    public LocalDirectDeviceItemModel? SelectedDevice
    {
      get => _selectedDevice;
      set
      {
        if (_selectedDevice != null)
        {
          _selectedDevice.IsSelected = false;
        }

        if (SetProperty(ref _selectedDevice, value) && value != null)
        {
          value.IsSelected = true;
        }
      }
    }

    public LocalDirectDeviceItemModel? ExpandedDevice
    {
      get => _expandedDevice;
      set
      {
      if (SetProperty(ref _expandedDevice, value))
      {
        // "ExpandedDevice" is already fired by SetProperty; explicitly re-fire
        // via OnPropertyChanged so code subscribers (fullscreen page) reliably
        // receive it regardless of any future refactoring.
        OnPropertyChanged(nameof(ExpandedDevice));
        OnPropertyChanged(nameof(IsDeviceExpanded));
        OnPropertyChanged(nameof(IsKanbanVisible));
      }
      }
    }

    public bool IsDeviceExpanded => ExpandedDevice != null;

    public bool IsKanbanVisible => !IsDeviceExpanded;

    public bool IsLeftPaneMaximized
    {
      get => _isLeftPaneMaximized;
      set
      {
        if (SetProperty(ref _isLeftPaneMaximized, value) && value)
        {
          IsRightPaneMaximized = false;
        }
        NotifyPaneLayoutChanged();
      }
    }

    public bool IsRightPaneMaximized
    {
      get => _isRightPaneMaximized;
      set
      {
        if (SetProperty(ref _isRightPaneMaximized, value) && value)
        {
          IsLeftPaneMaximized = false;
        }
        NotifyPaneLayoutChanged();
      }
    }

    public bool ShowLeftPane => !IsRightPaneMaximized;
    public bool ShowRightPane => !IsLeftPaneMaximized;
    public bool ShowPaneSplitter => ShowLeftPane && ShowRightPane;
    public int LeftPaneColumnSpan => IsLeftPaneMaximized ? 3 : 1;
    public int RightPaneColumn => IsRightPaneMaximized ? 0 : 2;
    public int RightPaneColumnSpan => IsRightPaneMaximized ? 3 : 1;

    public DashboardPanelModel()
    {
      ReloadDevices();
      // 修改时间：2026-05-28  修改原因：订阅登录状态变更，自动启动/停止服务器 SSE 并触发本地设备同步
      SessionService.LoginStateChanged += OnLoginStateChanged;
      _serverService.StatusChanged += OnServerStatusChanged;
      // 如果已登录（例如保存了 token），立即启动
      if (CanUseRemoteCollection())
      {
        _serverService.Start();
        _ = SyncCloudDevicesAsync();
      }
    }

    public void SetMainPanel(MainPanelModel? mainPanel)
    {
      if (_mainPanel != null)
      {
        _mainPanel.DashboardDataSync -= OnMainPanelData;
      }

      _mainPanel = mainPanel;
      if (_mainPanel != null)
      {
        _mainPanel.DashboardDataSync += OnMainPanelData;
      }

    }

    public void ReloadDevices()
    {
      var configs = _deviceDb.LoadAllDevices();
      var existing = Devices.ToDictionary(d => d.Id);

      Devices.Clear();
      foreach (var config in configs)
      {
        if (existing.TryGetValue(config.Id, out var old))
        {
          old.Config.DisplayName = config.DisplayName;
          old.Config.PortName = config.PortName;
          old.Config.BaudRate = config.BaudRate;
          old.Config.EnableDataSync = config.EnableDataSync;
          old.Config.LastConnectedAt = config.LastConnectedAt;
          old.Config.SortOrder = config.SortOrder;
          old.EnableDataSync = config.EnableDataSync;
          old.RefreshConfigDisplay();
          old.ClearLiveDisplay();
          old.Status = LocalDirectConnectionStatus.Disconnected;
          Devices.Add(old);
          continue;
        }

        var item = new LocalDirectDeviceItemModel(config);
        item.Status = LocalDirectConnectionStatus.Disconnected;
        Devices.Add(item);
      }
    }

    public string AddDevice(string name)
    {
      name = name.Trim();
      if (string.IsNullOrWhiteSpace(name))
      {
        return "请输入设备名称";
      }

      var config = new LocalDirectDeviceConfig
      {
        DisplayName = name,
        PortName = string.Empty,
        BaudRate = 2400,
        SortOrder = Devices.Count == 0 ? 0 : Devices.Min(d => d.Config.SortOrder) - 1
      };
      _deviceDb.SaveDevice(config);

      var item = new LocalDirectDeviceItemModel(config);
      Devices.Insert(0, item);
      SelectedDevice = item;
      return string.Empty;
    }

    public void MoveDeviceUp(string id)
    {
      var item = FindItem(id);
      if (item == null)
      {
        return;
      }

      var index = Devices.IndexOf(item);
      if (index <= 0)
      {
        return;
      }

      Devices.Move(index, index - 1);
      PersistDeviceOrder();
    }

    public void MoveDeviceDown(string id)
    {
      var item = FindItem(id);
      if (item == null)
      {
        return;
      }

      var index = Devices.IndexOf(item);
      if (index < 0 || index >= Devices.Count - 1)
      {
        return;
      }

      Devices.Move(index, index + 1);
      PersistDeviceOrder();
    }

    public string UpdateDevice(string id, string name)
    {
      var item = FindItem(id);
      if (item == null)
      {
        return "设备不存在";
      }

      if (item.IsBound)
      {
        return "请先停止采集后再修改";
      }

      name = name.Trim();
      if (string.IsNullOrWhiteSpace(name))
      {
        return "请输入设备名称";
      }

      item.Config.DisplayName = name;
      item.Config.UpdatedAt = DateTime.Now;
      _deviceDb.SaveDevice(item.Config);
      item.RefreshConfigDisplay();
      return string.Empty;
    }

    public string RemoveDevice(string id)
    {
      var item = FindItem(id);
      if (item == null)
      {
        return "设备不存在";
      }

      if (item.IsBound)
      {
        UnbindDevice(id);
      }

      _deviceDb.DeleteDevice(id);
      Devices.Remove(item);

      if (SelectedDevice?.Id == id)
      {
        SelectedDevice = null;
      }
      if (ExpandedDevice?.Id == id)
      {
        ExpandedDevice = null;
      }

      RebuildGlobalRecent();
      return string.Empty;
    }

    public string PrepareBindDevice(string id, string port, int baudRate)
    {
      var item = FindItem(id);
      if (item == null)
      {
        return "设备不存在";
      }

      port = port.Trim().ToUpperInvariant();
      if (string.IsNullOrWhiteSpace(port))
      {
        return "请选择串口";
      }
      if (baudRate <= 0)
      {
        return "请输入有效波特率";
      }

      if (Devices.Any(d => d.Id != id
          && d.IsBound
          && d.Config.PortName.Equals(port, StringComparison.OrdinalIgnoreCase)))
      {
        return "该串口已被其他本地采集配置使用";
      }

      if (_mainPanel == null)
      {
        return "主页尚未初始化，请稍后再试";
      }

      item.Config.PortName = port;
      item.Config.BaudRate = baudRate;
      item.Config.UpdatedAt = DateTime.Now;
      _deviceDb.SaveDevice(item.Config);
      item.RefreshConfigDisplay();
      item.ClearLiveDisplay();
      item.Status = LocalDirectConnectionStatus.Connecting;
      SelectedDevice = item;
      RebuildGlobalRecent();
      return string.Empty;
    }

    public void ConnectBoundDevice(string id, Func<bool> getCancel, Action<bool, string?> onFinished)
    {
      var item = FindItem(id);
      if (item == null)
      {
        onFinished(false, "设备不存在");
        return;
      }

      if (_mainPanel == null)
      {
        item.Status = LocalDirectConnectionStatus.Disconnected;
        onFinished(false, "主页尚未初始化");
        return;
      }

      var port = item.Config.PortName;
      var baud = item.Config.BaudRate;
      _mainPanel.ManualConnect(port, baud, getCancel, success =>
      {
        RunOnUiThread(() =>
        {
          if (success)
          {
            _userConnectedPorts.Add(NormalizePort(port));
            item.Status = LocalDirectConnectionStatus.Connected;
            item.Config.LastConnectedAt = DateTime.Now;
            item.Config.UpdatedAt = DateTime.Now;
            _deviceDb.SaveDevice(item.Config);
            MoveDeviceToFront(item);
            item.RefreshConfigDisplay();
            onFinished(true, null);
            return;
          }

          _userConnectedPorts.Remove(NormalizePort(port));
          item.Status = LocalDirectConnectionStatus.Disconnected;
          onFinished(false, getCancel() ? "已取消采集连接" : "开始采集失败，请检查串口是否被占用及波特率");
        });
      });
    }

    public void UnbindDevice(string id)
    {
      var item = FindItem(id);
      if (item == null)
      {
        return;
      }

      var port = item.Config.PortName;
      if (!string.IsNullOrWhiteSpace(port))
      {
        _userConnectedPorts.Remove(NormalizePort(port));
        _mainPanel?.ReleasePort(port);
      }

      item.Config.PortName = string.Empty;
      item.Config.UpdatedAt = DateTime.Now;
      _deviceDb.SaveDevice(item.Config);
      item.RefreshConfigDisplay();
      item.ResetOnUnbind();
      RebuildGlobalRecent();
    }

    public string StartRecording(string id)
    {
      var item = FindItem(id);
      if (item == null)
      {
        return "设备不存在";
      }
      if (!item.IsBound)
      {
        return "请先选择串口并开始本地采集";
      }
      if (item.IsRecording)
      {
        return string.Empty;
      }

      item.BeginRecordingSession();
      RebuildGlobalRecent();
      return string.Empty;
    }

    public void StopRecording(string id)
    {
      FindItem(id)?.StopRecordingSession();
      RebuildGlobalRecent();
    }

    public void ExpandDevice(string id)
    {
      var item = FindItem(id);
      if (item == null)
      {
        ExpandedDevice = null;
        return;
      }

      ExpandedDevice = item;
    }

    public void CollapseExpanded()
    {
      ExpandedDevice = null;
    }

    public void ToggleLeftPaneMaximize()
    {
      IsLeftPaneMaximized = !IsLeftPaneMaximized;
    }

    public void ToggleRightPaneMaximize()
    {
      IsRightPaneMaximized = !IsRightPaneMaximized;
    }

    // 修改时间：2026-05-28  修改原因：同步开关改为调用异步方法（注册服务器设备）
    public void SaveEnableDataSync(string id, bool enabled)
    {
      _ = SetEnableDataSyncAsync(id, enabled);
    }

    public void Shutdown()
    {
      // 修改时间：2026-05-28  修改原因：取消登录事件订阅并停止服务器 SSE 连接
      SessionService.LoginStateChanged -= OnLoginStateChanged;
      _serverService.StatusChanged -= OnServerStatusChanged;
      _serverService.Dispose();
      if (_mainPanel != null)
      {
        _mainPanel.DashboardDataSync -= OnMainPanelData;
      }
      _syncService.Dispose();
    }

    // ── 服务器 SSE 与设备同步 ────────────────────────────────────

    private void OnLoginStateChanged(object? sender, EventArgs e)
    {
      if (CanUseRemoteCollection())
      {
        _serverService.Start();
        _ = SyncCloudDevicesAsync();
      }
      else
      {
        _serverService.Stop();
      }
      OnPropertyChanged(nameof(IsServerConnected));
    }

    private void OnServerStatusChanged(object? sender, EventArgs e)
    {
      ServerStatusText = _serverService.StatusText;
      OnPropertyChanged(nameof(IsServerConnected));
    }

    /// <summary>
    /// 将所有 EnableDataSync=true 但尚未同步（ServerDeviceId 为空）的本地设备注册到服务器。
    /// </summary>
    public async System.Threading.Tasks.Task SyncUnsyncedDevicesAsync()
    {
      var serverUrl = Utils.Config.Cfg.ServerUrl?.Trim();
      var token = Utils.Config.Cfg.UserToken?.Trim();
      if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
        return;
      if (!Utils.Config.Cfg.EnableDataSync)
        return;

      var toSync = Devices
          .Where(d => string.IsNullOrWhiteSpace(d.Config.ServerDeviceId))
          .ToList();

      foreach (var item in toSync)
      {
        var businessId = await _registryService.SyncLocalDeviceAsync(
            serverUrl, token, item.Id, item.DisplayName);
        if (!string.IsNullOrWhiteSpace(businessId))
        {
          item.Config.ServerDeviceId = businessId;
          item.Config.UpdatedAt = DateTime.Now;
          _deviceDb.SaveDevice(item.Config);
        }
      }
    }

    public async System.Threading.Tasks.Task SyncCloudDevicesAsync()
    {
      await ImportServerManualDevicesAsync();
      await SyncUnsyncedDevicesAsync();
    }

    private async System.Threading.Tasks.Task ImportServerManualDevicesAsync()
    {
      var serverUrl = Utils.Config.Cfg.ServerUrl?.Trim();
      var token = Utils.Config.Cfg.UserToken?.Trim();
      if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
        return;

      List<DeviceRegistryItem> serverDevices;
      try
      {
        serverDevices = await _registryService.GetMyDevicesAsync(serverUrl, token);
      }
      catch
      {
        return;
      }

      var changed = false;
      foreach (var serverDevice in serverDevices.Where(d =>
          string.Equals(d.SourceType, "manual", StringComparison.OrdinalIgnoreCase)
          && !string.IsNullOrWhiteSpace(d.BusinessDeviceId)))
      {
        if (Devices.Any(d => string.Equals(d.Config.ServerDeviceId, serverDevice.BusinessDeviceId, StringComparison.OrdinalIgnoreCase)))
        {
          continue;
        }

        var config = new LocalDirectDeviceConfig
        {
          Id = "server-" + serverDevice.BusinessDeviceId,
          DisplayName = string.IsNullOrWhiteSpace(serverDevice.Name) ? serverDevice.BusinessDeviceId : serverDevice.Name,
          PortName = string.Empty,
          BaudRate = 2400,
          EnableDataSync = true,
          ServerDeviceId = serverDevice.BusinessDeviceId,
          CreatedAt = DateTime.Now,
          UpdatedAt = DateTime.Now,
          SortOrder = Devices.Count == 0 ? 0 : Devices.Min(d => d.Config.SortOrder) - 1
        };
        _deviceDb.SaveDevice(config);
        Devices.Insert(0, new LocalDirectDeviceItemModel(config));
        changed = true;
      }

      if (changed)
      {
        RebuildGlobalRecent();
      }
    }

    /// <summary>
    /// 开关某设备的数据同步；若开启且已登录则立即注册到服务器。
    /// </summary>
    public async System.Threading.Tasks.Task SetEnableDataSyncAsync(string id, bool enabled)
    {
      var item = FindItem(id);
      if (item == null) return;

      item.EnableDataSync = enabled;
      item.Config.EnableDataSync = enabled;
      item.Config.UpdatedAt = DateTime.Now;

      if (enabled && string.IsNullOrWhiteSpace(item.Config.ServerDeviceId))
      {
        var serverUrl = Utils.Config.Cfg.ServerUrl?.Trim();
        var token = Utils.Config.Cfg.UserToken?.Trim();
        if (!string.IsNullOrWhiteSpace(serverUrl) && !string.IsNullOrWhiteSpace(token))
        {
          var businessId = await _registryService.SyncLocalDeviceAsync(
              serverUrl, token, item.Id, item.DisplayName);
          if (!string.IsNullOrWhiteSpace(businessId))
          {
            item.Config.ServerDeviceId = businessId;
          }
        }
      }

      _deviceDb.SaveDevice(item.Config);
    }


    private void OnMainPanelData(ModelNewDataParam data)
    {
      if (string.IsNullOrWhiteSpace(data.PortName))
      {
        return;
      }

      var port = NormalizePort(data.PortName);
      if (!_userConnectedPorts.Contains(port))
      {
        return;
      }

      foreach (var item in Devices.Where(d =>
          d.IsBound
          && NormalizePort(d.Config.PortName) == port))
      {
        ApplyMainData(item, data);
      }
    }

    private void ApplyMainData(LocalDirectDeviceItemModel item, ModelNewDataParam data)
    {
      var update = ToUpdate(item.Id, data);
      item.ApplyLiveData(update);

      if (!item.IsRecording)
      {
        return;
      }

      PushGlobalRecent(item, update);
      _deviceDb.AddDeviceData(item.Id, update);
      if (Utils.Config.Cfg.EnableDataSync)
      {
        if (string.IsNullOrWhiteSpace(item.Config.ServerDeviceId))
        {
          _ = SetEnableDataSyncAsync(item.Id, true);
        }
        _syncService.Enqueue(item.Config, update);
      }
    }

    private void SyncAllBoundDevicesFromMain()
    {
      foreach (var item in Devices.Where(d => d.IsBound))
      {
        SyncDeviceFromMain(item, rebuildGlobal: false);
      }
      RebuildGlobalRecent();
    }

    private void SyncDeviceFromMain(LocalDirectDeviceItemModel item, bool rebuildGlobal = true)
    {
      if (_mainPanel == null || !item.IsBound)
      {
        return;
      }

      var port = item.Config.PortName;
      var live = _mainPanel.GetLiveValueByPort(port);
      if (live != null)
      {
        item.ApplySnapshot(live.CurrValue, live.DevName, live.CurrUnit, live.Material, DateTime.Now);
      }

      var rows = _mainPanel.GetRecentRowsByPort(port, 10)
          .Select(r => new DashboardFeedRowModel
          {
            Time = r.Stime,
            DeviceDisplayName = item.DisplayName,
            PortName = r.Com,
            ShowValue = r.Value,
            UnitName = r.UnitName,
            Material = r.Material,
            DeviceName = r.DevName
          })
          .ToList();
      item.ImportRecentRows(rows);

      if (rebuildGlobal)
      {
        RebuildGlobalRecent();
      }
    }

    private void RebuildGlobalRecent()
    {
      GlobalRecentItems.Clear();
      var merged = Devices
          .SelectMany(d => d.RecordedItems)
          .OrderByDescending(r => r.Time)
          .Take(10)
          .ToList();
      foreach (var row in merged)
      {
        GlobalRecentItems.Add(row);
      }
    }

    private static string NormalizePort(string port)
    {
      return port.Trim().ToUpperInvariant();
    }

    private void PushGlobalRecent(LocalDirectDeviceItemModel item, LocalDirectDataUpdate update)
    {
      GlobalRecentItems.Insert(0, new DashboardFeedRowModel
      {
        Time = update.CreateTime,
        DeviceDisplayName = item.DisplayName,
        PortName = update.PortName,
        ShowValue = update.ShowValue,
        UnitName = update.UnitName,
        Material = update.Material,
        DeviceName = update.DeviceName
      });

      while (GlobalRecentItems.Count > 10)
      {
        GlobalRecentItems.RemoveAt(GlobalRecentItems.Count - 1);
      }
    }

    private static LocalDirectDataUpdate ToUpdate(string configId, ModelNewDataParam data)
    {
      return new LocalDirectDataUpdate
      {
        ConfigId = configId,
        PortName = data.PortName,
        DeviceId = data.DeviceId,
        DeviceName = data.DeviceName,
        UnitName = data.UnitName,
        Material = data.Material,
        ShowValue = data.ShowValue,
        Value = data.Value,
        DeviceCode = data.DeviceCode,
        UnitCode = data.UnitCode,
        RawData = data.Data,
        CreateTime = data.CreateTime
      };
    }

    private void NotifyPaneLayoutChanged()
    {
      OnPropertyChanged(nameof(ShowLeftPane));
      OnPropertyChanged(nameof(ShowRightPane));
      OnPropertyChanged(nameof(ShowPaneSplitter));
      OnPropertyChanged(nameof(LeftPaneColumnSpan));
      OnPropertyChanged(nameof(RightPaneColumn));
      OnPropertyChanged(nameof(RightPaneColumnSpan));
    }

    private LocalDirectDeviceItemModel? FindItem(string id)
    {
      return Devices.FirstOrDefault(d => d.Id == id);
    }

    private static bool CanUseRemoteCollection()
    {
      return Utils.Config.Cfg.EnableServerMonitorDevices
          && Utils.Config.Cfg.EnableDataSync
          && !string.IsNullOrWhiteSpace(Utils.Config.Cfg.UserToken);
    }

    private void MoveDeviceToFront(LocalDirectDeviceItemModel item)
    {
      var index = Devices.IndexOf(item);
      if (index > 0)
      {
        Devices.Move(index, 0);
        PersistDeviceOrder();
      }
    }

    private void PersistDeviceOrder()
    {
      for (var i = 0; i < Devices.Count; i++)
      {
        Devices[i].Config.SortOrder = i;
      }
      _deviceDb.SaveDeviceSortOrders(Devices.Select(d => d.Config));
    }

    private static void RunOnUiThread(Action action)
    {
      var dispatcher = Application.Current?.Dispatcher;
      if (dispatcher == null || dispatcher.CheckAccess())
      {
        action();
        return;
      }

      dispatcher.BeginInvoke(action);
    }
  }
}
