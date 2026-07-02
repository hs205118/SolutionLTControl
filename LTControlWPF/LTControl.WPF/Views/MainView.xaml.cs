using LTBLL;
using LTBLL.Services;
using LTBLL.Utils;
using LTControl.ViewModels;
using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace LTControl.Views;

public partial class MainView : UserControl
{
    protected bool _IsScaning { get; set; } = false;
    private int _iconClickCount = 0;
    private DateTime _lastIconClick = DateTime.MinValue;
    private DispatcherTimer? _toastTimer;
    private readonly EventHandler _loginStateChangedHandler;
    // 修改时间：2026-05-28  修改原因：主页按钮连击10次触发服务器设置窗口
    private int _mainBtnClickCount = 0;
    private DateTime _lastMainBtnClick = DateTime.MinValue;

    public MainView()
    {
        InitializeComponent();
        DataContext = new MainViewModel();

        SetScanWaiting(true);
        mainPanel.Data.scanComplete = Scancomplete;
        dashboardPanel.SetMainPanel(mainPanel.Data);

        if (!string.IsNullOrEmpty(Config.IconImage) && System.IO.File.Exists(Config.IconImage))
        {
            imgIcon.Source = new BitmapImage(new Uri(Config.IconImage, UriKind.Absolute));
        }

        // 修改时间：2026-05-28  修改原因：订阅登录状态变化，刷新左下角登录状态按钮
        _loginStateChangedHandler = (_, _) => Dispatcher.BeginInvoke(new Action(() =>
        {
            RefreshLoginButton();
            RefreshFeatureVisibility();
        }));
        SessionService.LoginStateChanged += _loginStateChangedHandler;
        Unloaded += MainView_Unloaded;
        RefreshLoginButton();
        RefreshFeatureVisibility();
    }

    private void MainView_Unloaded(object sender, RoutedEventArgs e)
    {
        SessionService.LoginStateChanged -= _loginStateChangedHandler;
        Unloaded -= MainView_Unloaded;
        _toastTimer?.Stop();
    }

    private void btnScan_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            if (_IsScaning)
            {
                mainPanel._StopScan = true;
                btnScan.IsEnabled = false;
            }
            else
            {
                mainPanel._StopScan = false;
                SetScanWaiting(true);
                mainPanel.Data.ReScanPort(() => mainPanel._StopScan);
            }
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    private void Scancomplete()
    {
        if (Dispatcher.CheckAccess())
        {
            SetScanWaiting(false);
            ShowToast(LocalizationManager.Instance.Translate("扫描完成"));
        }
        else
        {
            Dispatcher.BeginInvoke(() =>
            {
                SetScanWaiting(false);
                ShowToast(LocalizationManager.Instance.Translate("扫描完成"));
            });
        }
    }

    public void SetScanWaiting(bool scanWaiting)
    {
        _IsScaning = scanWaiting;
        btnScan_icon.Visibility = scanWaiting ? Visibility.Collapsed : Visibility.Visible;
        btnScan_progs.Visibility = scanWaiting ? Visibility.Visible : Visibility.Collapsed;
        btnScan.IsEnabled = true;
    }

    private void RefreshFeatureVisibility()
    {
        var showDashboard = DashboardPanel.ShouldShowDashboardEntry();
        btnDashboard.Visibility = showDashboard ? Visibility.Visible : Visibility.Collapsed;
        if (!showDashboard && dashboardPanel.Visibility == Visibility.Visible)
        {
            ShowPanel("main");
        }
    }

    private void ShowToast(string msg, int durationMs = 2500)
    {
        toastText.Text = msg;
        toastBorder.Visibility = Visibility.Visible;
        _toastTimer?.Stop();
        _toastTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(durationMs) };
        _toastTimer.Tick += (s, e) =>
        {
            _toastTimer.Stop();
            toastBorder.Visibility = Visibility.Collapsed;
        };
        _toastTimer.Start();
    }

    private void btnSetting_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            var ws = new WinSetting { Owner = MainWindow.Instance, MainPanel = mainPanel };
            ws.ShowDialog();
            dashboardPanel.RefreshFeatureVisibility();
            RefreshFeatureVisibility();
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    private void btnMain_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            // 连续点击 10 次（10秒内）触发服务器设置
            var now = DateTime.Now;
            if ((now - _lastMainBtnClick).TotalSeconds > 10)
                _mainBtnClickCount = 0;
            _lastMainBtnClick = now;
            _mainBtnClickCount++;
            if (_mainBtnClickCount >= 10)
            {
                _mainBtnClickCount = 0;
                var win = new ServerSettingsWindow { Owner = MainWindow.Instance };
                win.ShowDialog();
                return;
            }

            ShowPanel("main");
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    private void btnData_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            // Must initialize DB BEFORE making panel visible to prevent crash in IsVisibleChanged
            dataPanel.Data.IniteDataUI();
            ShowPanel("data");
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    private void btnUser_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            ShowPanel("user");
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    private void btnDashboard_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            if (!DashboardPanel.ShouldShowDashboardEntry())
            {
                ShowToast("数据看板未启用");
                return;
            }
            dashboardPanel.SetMainPanel(mainPanel.Data);
            dashboardPanel.RefreshFeatureVisibility();
            ShowPanel("dashboard");
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    private void ShowPanel(string panel)
    {
        mainPanel.Visibility = panel == "main" ? Visibility.Visible : Visibility.Collapsed;
        dataPanel.Visibility = panel == "data" ? Visibility.Visible : Visibility.Collapsed;
        dashboardPanel.Visibility = panel == "dashboard" ? Visibility.Visible : Visibility.Collapsed;
        userPanel.Visibility = panel == "user" ? Visibility.Visible : Visibility.Collapsed;

        var active = (Brush)FindResource("PrimaryLight");
        btnMain.Background = panel == "main" ? active : Brushes.Transparent;
        btnData.Background = panel == "data" ? active : Brushes.Transparent;
        btnDashboard.Background = panel == "dashboard" ? active : Brushes.Transparent;
    }

    private void imgIcon_PointerPressed(object sender, MouseButtonEventArgs e)
    {
        try
        {
            var now = DateTime.Now;
            if ((now - _lastIconClick).TotalSeconds > 2)
                _iconClickCount = 0;
            _lastIconClick = now;
            _iconClickCount++;

            if (_iconClickCount < 5) return;
            _iconClickCount = 0;

            var comdLst = mainPanel.Data.GetPorts();
            InputMessage.Show(
                msg: LocalizationManager.Instance.Translate("请输入设备信息"),
                comdLst, mainPanel: mainPanel,
                host: MainWindow.Instance);
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    // 修改时间：2026-05-28  修改原因：左下角登录状态按钮 — 刷新显示与点击逻辑
    private void RefreshLoginButton()
    {
        bool loggedIn = !string.IsNullOrWhiteSpace(Config.Cfg.UserToken);
        pnlLoginBtn_Guest.Visibility = loggedIn ? Visibility.Collapsed : Visibility.Visible;
        pnlLoginBtn_User.Visibility  = loggedIn ? Visibility.Visible   : Visibility.Collapsed;

        if (loggedIn)
        {
            var code = Config.Cfg.UserCode ?? string.Empty;
            txtLoginBtn_Initial.Text = code.Length > 0 ? code[0].ToString().ToUpper() : "U";
            txtLoginBtn_Code.Text    = code.Length > 6 ? code[..6] : code;
            btnLoginStatus.ToolTip   = $"{Config.Cfg.UserName} ({Config.Cfg.UserCode})\n点击查看账号信息";
        }
        else
        {
            btnLoginStatus.ToolTip = "未登录 - 点击登录账号";
        }
    }

    private void btnLoginStatus_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            bool loggedIn = !string.IsNullOrWhiteSpace(Config.Cfg.UserToken);
            if (!loggedIn)
            {
                // 弹出登录窗口
                var win = new LoginWindow { Owner = MainWindow.Instance };
                win.ShowDialog();
                RefreshLoginButton();
            }
            else
            {
                // 已登录 → 跳转到用户信息面板
                ShowPanel("user");
            }
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }
}
