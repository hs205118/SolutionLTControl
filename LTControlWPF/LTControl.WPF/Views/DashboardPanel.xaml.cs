using LTBLL.Dashboard;
using LTBLL.Services;
using LTControl.Views.Dashboard;
using System;
using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;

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
        Loaded   += DashboardPanel_Loaded;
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
        SessionService.LoginStateChanged += OnLoginStateChanged;
    }

    private void DashboardPanel_Unloaded(object sender, RoutedEventArgs e)
    {
        SessionService.LoginStateChanged -= OnLoginStateChanged;
        _model.Shutdown();
    }

    private void OnLoginStateChanged(object? sender, EventArgs e)
    {
        // 登录/登出时刷新本地设备和服务器同步
        Dispatcher.BeginInvoke(new System.Action(() =>
        {
            _model.ReloadDevices();
            _ = _model.SyncCloudDevicesAsync();
        }));
    }

    private void Model_PropertyChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName is nameof(DashboardPanelModel.IsDeviceExpanded)
            or nameof(DashboardPanelModel.IsKanbanVisible))
        {
            UpdateViewVisibility();
        }
    }

    private void UpdateViewVisibility()
    {
        localPage.Visibility      = _model.IsKanbanVisible    ? Visibility.Visible : Visibility.Collapsed;
        fullscreenPage.Visibility = _model.IsDeviceExpanded   ? Visibility.Visible : Visibility.Collapsed;
    }
}
