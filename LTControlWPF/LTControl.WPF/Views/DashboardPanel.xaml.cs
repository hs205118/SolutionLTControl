// 修改时间：2026-05-28  修改原因：服务器数据Tab改为内嵌WebView2，移除原生SSE绑定代码
using LTBLL.Dashboard;
using LTBLL.Services;
using LTBLL.Utils;
using LTControl.Views.Dashboard;
using System;
using System.ComponentModel;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

namespace LTControl.Views;

public partial class DashboardPanel : UserControl
{
    private readonly DashboardPanelModel _model = new();
    private bool _webViewReady = false;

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
        _ = InitWebViewAsync();
    }

    private void DashboardPanel_Unloaded(object sender, RoutedEventArgs e)
    {
        SessionService.LoginStateChanged -= OnLoginStateChanged;
        _model.Shutdown();
    }

    private void OnLoginStateChanged(object? sender, EventArgs e)
    {
        Dispatcher.BeginInvoke(NavigateDashboard);
    }

    private async Task InitWebViewAsync()
    {
        try
        {
            await wvServer.EnsureCoreWebView2Async(null);
            _webViewReady = true;
            NavigateDashboard();
        }
        catch (Exception ex)
        {
            // WebView2 运行时未安装，降级为提示
            Dispatcher.Invoke(() =>
            {
                pnlWebNotLoggedIn.Visibility = Visibility.Visible;
                var tb = (System.Windows.Controls.TextBlock)((System.Windows.Controls.StackPanel)pnlWebNotLoggedIn).Children[1];
                tb.Text = $"WebView2 运行时未安装，无法显示看板。({ex.Message})";
            });
        }
    }

    private void NavigateDashboard()
    {
        if (!_webViewReady) return;
        var token     = Config.Cfg.UserToken;
        var serverUrl = Config.Cfg.ServerUrl;
        if (string.IsNullOrWhiteSpace(token) || string.IsNullOrWhiteSpace(serverUrl))
        {
            wvServer.Visibility           = Visibility.Collapsed;
            pnlWebNotLoggedIn.Visibility  = Visibility.Visible;
            return;
        }
        pnlWebNotLoggedIn.Visibility = Visibility.Collapsed;
        wvServer.Visibility          = Visibility.Visible;
        wvServer.Source = new Uri($"{serverUrl.TrimEnd('/')}/api/dashboard/wpf?token={Uri.EscapeDataString(token)}");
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

    // 修改时间：2026-05-28  修改原因：保留同步按钮，点击后将本地设备注册到服务器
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