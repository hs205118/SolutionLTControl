using LTBLL.Dashboard;
using LTBLL.Utils;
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
        txtServerHint.Text = $"服务器: {Config.Cfg.ServerUrl}\n看板地址: {Config.Cfg.DashboardUrl}";
    }

    private void DashboardPanel_Unloaded(object sender, RoutedEventArgs e)
    {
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

    private void btnOpenOldDashboard_Click(object sender, RoutedEventArgs e)
    {
        var url = Config.Cfg.DashboardUrl;
        if (string.IsNullOrWhiteSpace(url))
        {
            url = $"{Config.Cfg.ServerUrl?.TrimEnd('/')}/api/dashboard/board";
        }
        var win = new DashboardWebViewWindow(url)
        {
            Owner = Window.GetWindow(this)
        };
        win.Show();
    }
}
