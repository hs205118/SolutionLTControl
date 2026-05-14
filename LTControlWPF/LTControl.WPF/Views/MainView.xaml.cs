using LTBLL;
using LTBLL.Utils;
using LTControl.ViewModels;
using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace LTControl.Views;

public partial class MainView : UserControl
{
    protected bool _IsScaning { get; set; } = false;
    private int _iconClickCount = 0;
    private DateTime _lastIconClick = DateTime.MinValue;

    public MainView()
    {
        InitializeComponent();
        DataContext = new MainViewModel();

        SetScanWaiting(true);
        mainPanel.Data.scanComplete = Scancomplete;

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
        }
        else
        {
            Dispatcher.BeginInvoke(() => SetScanWaiting(false));
        }
    }

    public void SetScanWaiting(bool scanWaiting)
    {
        _IsScaning = scanWaiting;
        btnScan_icon.Visibility = scanWaiting ? Visibility.Collapsed : Visibility.Visible;
        btnScan_progs.Visibility = scanWaiting ? Visibility.Visible : Visibility.Collapsed;
        btnScan.IsEnabled = true;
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
            dataPanel.Visibility = Visibility.Collapsed;
            mainPanel.Visibility = Visibility.Visible;
            btnData.Background = Brushes.Transparent;
            btnMain.Background = new SolidColorBrush(Color.FromArgb(0x66, 0xFA, 0xF0, 0xE6));
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    private void btnData_Click(object sender, RoutedEventArgs e)
    {
        mainPanel.Visibility = Visibility.Collapsed;
        btnData.Background = new SolidColorBrush(Color.FromArgb(0x66, 0xFA, 0xF0, 0xE6));
        btnMain.Background = Brushes.Transparent;

        try
        {
            dataPanel.Visibility = Visibility.Visible;
            dataPanel.panel_mask.Visibility = Visibility.Visible;
            dataPanel.Data.IniteDataUI();
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
        finally
        {
            dataPanel.panel_mask.Visibility = Visibility.Collapsed;
        }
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
