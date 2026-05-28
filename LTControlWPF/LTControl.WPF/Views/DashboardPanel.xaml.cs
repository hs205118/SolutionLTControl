using LTBLL.Dashboard;
using LTBLL.Utils;
using LTControl.Views.Dashboard;
using System;
using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace LTControl.Views;

public partial class DashboardPanel : UserControl
{
    private readonly DashboardPanelModel _model = new();

    public DashboardPanel()
    {
        InitializeComponent();
        localPage.AttachModel(_model);
        fullscreenPage.AttachShell(_model);
        _model.PropertyChanged += Model_PropertyChanged;
        // 修改时间：2026-05-28  修改原因：绑定服务器设备列表 + 订阅服务器状态变更
        _model.ServerDevices.CollectionChanged += (_, _) => RefreshServerEmptyState();
        icServerDevices.ItemsSource = _model.ServerDevices;
        Loaded += DashboardPanel_Loaded;
        Unloaded += DashboardPanel_Unloaded;
        UpdateViewVisibility();
    }

    public DashboardPanelModel Model => _model;

    public void SetMainPanel(LTBLL.MainPanelModel mainPanel)
    {
        _model.SetMainPanel(mainPanel);
    }

    private void DashboardPanel_Loaded(object sender, RoutedEventArgs e)
    {
        // 修改时间：2026-05-28  修改原因：初始化服务器状态 + 空状态 UI
        RefreshServerStatus();
        RefreshServerEmptyState();
        _model.PropertyChanged += Model_ServerStatusChanged;
    }

    private void DashboardPanel_Unloaded(object sender, RoutedEventArgs e)
    {
        _model.PropertyChanged -= Model_ServerStatusChanged;
        _model.Shutdown();
    }

    private void Model_PropertyChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName is nameof(DashboardPanelModel.IsDeviceExpanded)
            or nameof(DashboardPanelModel.IsKanbanVisible))
        {
            UpdateViewVisibility();
        }
    }

    // 修改时间：2026-05-28  修改原因：响应服务器连接状态变化，更新状态指示点颜色和文字
    private void Model_ServerStatusChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName is nameof(DashboardPanelModel.ServerStatusText)
            or nameof(DashboardPanelModel.IsServerConnected))
        {
            RefreshServerStatus();
        }
    }

    private void RefreshServerStatus()
    {
        if (!Dispatcher.CheckAccess()) { Dispatcher.Invoke(RefreshServerStatus); return; }
        txtServerStatus.Text = _model.ServerStatusText;
        ellConnStatus.Fill = _model.IsServerConnected
            ? new SolidColorBrush(Color.FromRgb(34, 197, 94))   // green
            : new SolidColorBrush(Color.FromRgb(245, 158, 11));  // amber
        txtServerHint.Text = string.IsNullOrWhiteSpace(Config.Cfg.UserToken)
            ? "请先登录账号"
            : $"账号: {Config.Cfg.UserName}  服务器: {Config.Cfg.ServerUrl}";
    }

    private void RefreshServerEmptyState()
    {
        if (!Dispatcher.CheckAccess()) { Dispatcher.Invoke(RefreshServerEmptyState); return; }
        var hasDevices = _model.ServerDevices.Count > 0;
        icServerDevices.Visibility = hasDevices ? Visibility.Visible : Visibility.Collapsed;
        panelServerEmpty.Visibility = hasDevices ? Visibility.Collapsed : Visibility.Visible;
    }

    private void UpdateViewVisibility()
    {
        localPage.Visibility = _model.IsKanbanVisible ? Visibility.Visible : Visibility.Collapsed;
        fullscreenPage.Visibility = _model.IsDeviceExpanded ? Visibility.Visible : Visibility.Collapsed;
    }

    private void btnOpenServerDashboard_Click(object sender, RoutedEventArgs e)
    {
        var serverUrl = Config.Cfg.ServerUrl;
        if (string.IsNullOrWhiteSpace(serverUrl))
        {
            Message.Show("请先在用户信息中配置服务器地址");
            return;
        }

        var token = Config.Cfg.UserToken;
        var dashboardUrl = $"{serverUrl.TrimEnd('/')}/api/dashboard/devices";
        if (!string.IsNullOrWhiteSpace(token))
        {
            dashboardUrl += $"?token={Uri.EscapeDataString(token)}";
        }

        var win = new DashboardWebViewWindow(dashboardUrl)
        {
            Owner = Window.GetWindow(this)
        };
        win.Show();
    }

    // 修改时间：2026-05-28  修改原因：新增"立即同步"按钮，将本地设备注册到服务器
    private void btnSyncNow_Click(object sender, RoutedEventArgs e)
    {
        if (string.IsNullOrWhiteSpace(Config.Cfg.UserToken))
        {
            Message.Show("请先登录账号");
            return;
        }
        _ = _model.SyncUnsyncedDevicesAsync();
        Message.Show("正在同步本地设备到服务器，请稍候…");
    }
}
