// 修改时间：2026-05-28  修改原因：服务器数据Tab改为内嵌WebView2，移除原生SSE绑定代码
using Microsoft.Web.WebView2.Core;
using LTBLL.Dashboard;
using LTBLL.Services;
using LTBLL.Utils;
using LTControl.Views.Dashboard;
using System;
using System.ComponentModel;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;

namespace LTControl.Views;

public partial class DashboardPanel : UserControl
{
    private readonly DashboardPanelModel _model = new();
    private readonly SessionService _sessionService = new();
    private readonly DispatcherTimer _dashboardStateTimer = new();
    private bool _webViewReady = false;
    private bool _isCheckingDashboardSession = false;
    private DashboardWebSection _currentWebSection = DashboardWebSection.LiveBoard;

    public DashboardPanel()
    {
        InitializeComponent();
        localPage.AttachModel(_model);
        fullscreenPage.AttachShell(_model);
        _dashboardStateTimer.Interval = TimeSpan.FromMinutes(1);
        _dashboardStateTimer.Tick += DashboardStateTimer_Tick;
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
        _dashboardStateTimer.Start();
        _ = InitWebViewAsync();
    }

    private void DashboardPanel_Unloaded(object sender, RoutedEventArgs e)
    {
        SessionService.LoginStateChanged -= OnLoginStateChanged;
        _dashboardStateTimer.Stop();
        _model.Shutdown();
    }

    private void OnLoginStateChanged(object? sender, EventArgs e)
    {
        Dispatcher.BeginInvoke(new Action(() => _ = RefreshDashboardAsync()));
    }

    // 修改时间：2026-06-03  修改原因：切换云端页签时复用 WebView 并导航到对应服务器页面
    private void DashboardTabs_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (dashboardTabs.SelectedItem is not TabItem selectedTab)
        {
            return;
        }

        if (selectedTab.Tag is not string sectionTag)
        {
            if (grdServerWebShell.Parent is Panel host)
            {
                host.Children.Remove(grdServerWebShell);
            }
            return;
        }

        _currentWebSection = ParseWebSection(sectionTag);
        AttachServerWebShell(selectedTab);
        _ = RefreshDashboardAsync(forceNavigate: true);
    }

    private static DashboardWebSection ParseWebSection(string tag) => tag switch
    {
        "UserCenter" => DashboardWebSection.UserCenter,
        "DeviceBindings" => DashboardWebSection.DeviceBindings,
        "ShareInvitations" => DashboardWebSection.ShareInvitations,
        _ => DashboardWebSection.LiveBoard,
    };

    private void AttachServerWebShell(TabItem tab)
    {
        if (grdServerWebShell.Parent is Panel currentHost)
        {
            currentHost.Children.Remove(grdServerWebShell);
        }

        tab.Content = grdServerWebShell;
        grdServerWebShell.Visibility = Visibility.Visible;
    }

    private async Task InitWebViewAsync()
    {
        try
        {
            await wvServer.EnsureCoreWebView2Async(null);
            wvServer.CoreWebView2.NavigationStarting += WvServer_NavigationStarting;
            wvServer.CoreWebView2.NewWindowRequested += WvServer_NewWindowRequested;
            wvServer.NavigationCompleted += WvServer_NavigationCompleted;
            _webViewReady = true;

            if (dashboardTabs.SelectedItem is TabItem { Tag: string })
            {
                await RefreshDashboardAsync();
            }
        }
        catch (Exception ex)
        {
            Dispatcher.Invoke(() => ShowNotLoggedInPrompt($"WebView2 运行时未安装，无法显示看板。({ex.Message})", showLoginButton: false));
        }
    }

    private async void DashboardStateTimer_Tick(object? sender, EventArgs e)
    {
        await RefreshDashboardAsync();
    }

    private async Task RefreshDashboardAsync(bool forceNavigate = false)
    {
        if (!_webViewReady || _isCheckingDashboardSession)
        {
            return;
        }

        if (dashboardTabs.SelectedItem is not TabItem { Tag: string })
        {
            return;
        }

        var serverUrl = Config.Cfg.ServerUrl?.Trim();
        if (string.IsNullOrWhiteSpace(serverUrl))
        {
            ShowNotLoggedInPrompt("请先配置服务器地址");
            return;
        }

        var token = Config.Cfg.UserToken?.Trim();
        if (string.IsNullOrWhiteSpace(token))
        {
            ShowNotLoggedInPrompt("请先登录账号以查看服务器页面");
            return;
        }

        _isCheckingDashboardSession = true;
        try
        {
            var sessionReady = await _sessionService.EnsureSessionAvailableAsync(validateToken: true);
            token = Config.Cfg.UserToken?.Trim();
            var refreshResult = DashboardPanelStateEvaluator.Evaluate(
                serverUrl,
                token,
                sessionReady,
                _currentWebSection,
                wvServer.Source);
            if (refreshResult.SurfaceState == DashboardPanelSurfaceState.SessionExpired)
            {
                ShowExpiredPrompt();
                return;
            }

            pnlWebNotLoggedIn.Visibility = Visibility.Collapsed;
            pnlWebExpired.Visibility = Visibility.Collapsed;
            wvServer.Visibility = Visibility.Visible;
            if ((forceNavigate || refreshResult.ShouldNavigate) && refreshResult.TargetUri is not null)
            {
                wvServer.Source = refreshResult.TargetUri;
            }
        }
        catch (Exception ex)
        {
            ShowNotLoggedInPrompt($"无法验证登录状态：{ex.Message}");
        }
        finally
        {
            _isCheckingDashboardSession = false;
        }
    }

    private void WvServer_NavigationStarting(object? sender, CoreWebView2NavigationStartingEventArgs e)
    {
        var serverUrl = Config.Cfg.ServerUrl?.Trim() ?? string.Empty;
        if (DashboardWebViewPolicy.IsAllowedNavigation(serverUrl, e.Uri))
        {
            return;
        }

        e.Cancel = true;
        Message.Show("当前为内嵌看板模式，已阻止跳转到外部浏览器。");
    }

    private void WvServer_NewWindowRequested(object? sender, CoreWebView2NewWindowRequestedEventArgs e)
    {
        e.Handled = true;
        var serverUrl = Config.Cfg.ServerUrl?.Trim() ?? string.Empty;
        if (DashboardWebViewPolicy.IsAllowedNavigation(serverUrl, e.Uri))
        {
            wvServer.CoreWebView2.Navigate(e.Uri);
        }
    }

    private void WvServer_NavigationCompleted(object? sender, CoreWebView2NavigationCompletedEventArgs e)
    {
        if (e.IsSuccess)
        {
            return;
        }

        ShowNotLoggedInPrompt($"服务器页面加载失败：{e.WebErrorStatus}");
    }

    private void ShowNotLoggedInPrompt(string message, bool showLoginButton = true)
    {
        txtWebPrompt.Text = message;
        btnOpenWebLogin.Visibility = showLoginButton ? Visibility.Visible : Visibility.Collapsed;
        pnlWebExpired.Visibility = Visibility.Collapsed;
        pnlWebNotLoggedIn.Visibility = Visibility.Visible;
        wvServer.Visibility = Visibility.Collapsed;
    }

    private void ShowExpiredPrompt()
    {
        pnlWebNotLoggedIn.Visibility = Visibility.Collapsed;
        pnlWebExpired.Visibility = Visibility.Visible;
        wvServer.Visibility = Visibility.Collapsed;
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

    private void btnOpenWebLogin_Click(object sender, RoutedEventArgs e)
    {
        var win = new LoginWindow { Owner = MainWindow.Instance };
        win.ShowDialog();
        _ = RefreshDashboardAsync(forceNavigate: true);
    }
}
