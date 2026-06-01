// 修改时间：2026-05-28  修改原因：服务器数据Tab改为内嵌WebView2，移除原生SSE绑定代码
using Microsoft.Web.WebView2.Core;
using LTBLL.Dashboard;
using LTBLL.Services;
using LTBLL.Utils;
using LTControl.Views.Dashboard;
using System;
using System.ComponentModel;
using System.Diagnostics;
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
    private DashboardWebSection _currentWebSection = DashboardWebSection.LiveBoard;
    private bool _webViewReady = false;
    private bool _isCheckingDashboardSession = false;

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

    private async Task InitWebViewAsync()
    {
        try
        {
            await wvServer.EnsureCoreWebView2Async(null);
            wvServer.CoreWebView2.NavigationStarting += WvServer_NavigationStarting;
            wvServer.NavigationCompleted += WvServer_NavigationCompleted;
            _webViewReady = true;
            await RefreshDashboardAsync();
        }
        catch (Exception ex)
        {
            // 修改时间：2026-06-01  修改原因：改为使用命名控件显示降级信息，避免依赖子元素索引
            Dispatcher.Invoke(() => ShowNotLoggedInPrompt($"WebView2 运行时未安装，无法显示看板。({ex.Message})", showLoginButton: false));
        }
    }

    // 修改时间：2026-06-01  修改原因：定时校验宿主登录态，发现 token 过期后显示遮罩而非继续展示旧页面
    private async void DashboardStateTimer_Tick(object? sender, EventArgs e)
    {
        await RefreshDashboardAsync();
    }

    // 修改时间：2026-06-01  修改原因：统一处理宿主登录态、过期遮罩和 WebView 导航刷新
    private async Task RefreshDashboardAsync()
    {
        if (!_webViewReady || _isCheckingDashboardSession)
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
            ShowNotLoggedInPrompt("请先登录账号以查看服务器看板");
            return;
        }

        _isCheckingDashboardSession = true;
        try
        {
            // 修改时间：2026-06-01  修改原因：token 失效时自动静默续签，避免用户未退出却反复看到登录提示
            var sessionReady = await _sessionService.EnsureSessionAvailableAsync(validateToken: true);
            token = Config.Cfg.UserToken?.Trim();
            // 修改时间：2026-06-01  修改原因：改由可测试的状态决策器统一返回 DashboardPanel 应展示的宿主状态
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
            if (refreshResult.ShouldNavigate && refreshResult.TargetUri is not null)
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

    // 修改时间：2026-06-01  修改原因：限制 WebView 仅允许访问同域 dashboard 路径，外链转系统浏览器打开
    private void WvServer_NavigationStarting(object? sender, CoreWebView2NavigationStartingEventArgs e)
    {
        var serverUrl = Config.Cfg.ServerUrl?.Trim() ?? string.Empty;
        if (DashboardWebViewPolicy.IsAllowedNavigation(serverUrl, e.Uri))
        {
            return;
        }

        e.Cancel = true;
        if (!Uri.TryCreate(e.Uri, UriKind.Absolute, out var uri))
        {
            return;
        }

        try
        {
            Process.Start(new ProcessStartInfo(uri.AbsoluteUri)
            {
                UseShellExecute = true,
            });
        }
        catch (Exception ex)
        {
            Message.Show($"无法打开外部链接：{ex.Message}");
        }
    }

    // 修改时间：2026-06-01  修改原因：宿主侧补充导航失败提示，避免 WebView 白屏无反馈
    private void WvServer_NavigationCompleted(object? sender, CoreWebView2NavigationCompletedEventArgs e)
    {
        if (e.IsSuccess)
        {
            return;
        }

        ShowNotLoggedInPrompt($"服务器看板加载失败：{e.WebErrorStatus}");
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

    private void NavigateToSection(DashboardWebSection section)
    {
        _currentWebSection = section;
        _ = RefreshDashboardAsync();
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

    // 修改时间：2026-06-01  修改原因：过期遮罩和未登录提示统一复用现有登录窗口入口
    private void btnOpenWebLogin_Click(object sender, RoutedEventArgs e)
    {
        var win = new LoginWindow { Owner = MainWindow.Instance };
        win.ShowDialog();
        _ = RefreshDashboardAsync();
    }

    // 修改时间：2026-06-01  修改原因：补充 WPF 中的网站端入口，允许在同一 WebView 中切换实时看板/总览/设备/会员中心
    private void btnLiveBoard_Click(object sender, RoutedEventArgs e)
    {
        NavigateToSection(DashboardWebSection.LiveBoard);
    }

    private void btnSiteOverview_Click(object sender, RoutedEventArgs e)
    {
        NavigateToSection(DashboardWebSection.Overview);
    }

    private void btnSiteDevices_Click(object sender, RoutedEventArgs e)
    {
        NavigateToSection(DashboardWebSection.Devices);
    }

    private void btnUserCenter_Click(object sender, RoutedEventArgs e)
    {
        NavigateToSection(DashboardWebSection.UserCenter);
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