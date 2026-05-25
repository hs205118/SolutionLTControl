using LTBLL;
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
            dashboardPanel.SetMainPanel(mainPanel.Data);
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

        var active = new SolidColorBrush(Color.FromArgb(0x66, 0xFA, 0xF0, 0xE6));
        btnMain.Background = panel == "main" ? active : Brushes.Transparent;
        btnData.Background = panel == "data" ? active : Brushes.Transparent;
        btnDashboard.Background = panel == "dashboard" ? active : Brushes.Transparent;
        btnUser.Background = panel == "user" ? active : Brushes.Transparent;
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
}
