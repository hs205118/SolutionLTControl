using LTBLL;
using LTBLL.Utils;
using LTControl.Localization;
using LTCore;
using System;
using System.ComponentModel;
using System.Linq;
using System.Collections.Specialized;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace LTControl.Views;

public partial class MainPanel : UserControl
{
    public bool _StopScan { get; set; } = false;

    private PropertyChangedEventHandler? _localizationHandler;

    public MainPanel()
    {
        InitializeComponent();

        if (int.TryParse(numHour.Text, out _)) numHour.Text = Config.Cfg.OnePacketTimeHour.ToString();
        if (int.TryParse(numMinute.Text, out _)) numMinute.Text = Config.Cfg.OnePacketTimeminute.ToString();
        if (int.TryParse(numSec.Text, out _)) numSec.Text = Config.Cfg.OnePacketTimeSecond.ToString();

        numHour.Text = Config.Cfg.OnePacketTimeHour.ToString();
        numMinute.Text = Config.Cfg.OnePacketTimeminute.ToString();
        numSec.Text = Config.Cfg.OnePacketTimeSecond.ToString();

        _wlog = new WinLogViewer();

        DataContext = Data;
        Data.LogInvoke += _wlog.Log;
        Data.LogInvoke += Log;
        Data.ShowMsgHandler = ShowMsg;
        Data.PanelItem.CollectionChanged += PanelItem_CollectionChanged;
        Data.ChartGroups.CollectionChanged += ChartGroups_CollectionChanged;
    }

    #region Log
    private WinLogViewer _wlog;

    public void ShowLogWindow() => _wlog.Show();
    public void HideLogWindow() => _wlog.Hide();

    public void Log(EnumMessageType eType, string strLog)
    {
        if (eType == EnumMessageType.E_LOGER) return;
        strLog = LocalizationManager.Instance.Translate(strLog);

        Dispatcher.BeginInvoke(() =>
        {
            if (eType == EnumMessageType.E_ERROR)
            {
                labStatusFlag.Background = Brushes.Red;
                labStatusFlagTxt.Text = "E";
            }
            else if (eType == EnumMessageType.E_WARN)
            {
                labStatusFlag.Background = Brushes.Orange;
                labStatusFlagTxt.Text = "W";
            }
            else
            {
                labStatusFlag.Background = new SolidColorBrush(Color.FromRgb(0x4C, 0xAF, 0x50));
                labStatusFlagTxt.Text = "I";
            }
            txtStatus.Text = $"[{DateTime.Now:HH:mm:ss}] {strLog}";
        });
    }
    #endregion

    public static readonly DependencyProperty DataProperty =
        DependencyProperty.Register(nameof(Data), typeof(MainPanelModel), typeof(MainPanel),
            new PropertyMetadata(new MainPanelModel()));

    public MainPanelModel Data
    {
        get => (MainPanelModel)GetValue(DataProperty);
        set => SetValue(DataProperty, value);
    }

    private void UserControl_Loaded(object sender, RoutedEventArgs e)
    {
        Data.StartMonitoring(() => _StopScan);
        UpdatePauseToolTip();
        _localizationHandler ??= (_, _) => UpdatePauseToolTip();
        LocalizationManager.Instance.PropertyChanged += _localizationHandler;
        Unloaded += MainPanel_Unloaded;
    }

    private void MainPanel_Unloaded(object sender, RoutedEventArgs e)
    {
        if (_localizationHandler != null)
            LocalizationManager.Instance.PropertyChanged -= _localizationHandler;
    }

    private void UpdatePauseToolTip()
    {
        var key = btnPause.Tag?.ToString() == "1" ? "提示_继续采集" : "提示_暂停采集";
        LocToolTip.SetKey(btnPause, key);
    }

    private void PanelItem_CollectionChanged(object? sender, NotifyCollectionChangedEventArgs e)
    {
        Dispatcher.BeginInvoke(() =>
        {
            if (tap.Items.Count > 0 && tap.SelectedIndex < 0)
                tap.SelectedIndex = 0;
        });
    }

    private void ChartGroups_CollectionChanged(object? sender, NotifyCollectionChangedEventArgs e)
    {
        Dispatcher.BeginInvoke(() =>
        {
            if (tapChart.Items.Count > 0 && tapChart.SelectedIndex < 0)
                tapChart.SelectedIndex = 0;
        });
    }

    #region Panel max/min toggle
    bool ismax1 = false;
    private void btnPanelMax1_Click(object sender, RoutedEventArgs e)
    {
        if (!ismax1)
        {
            grdMain.ColumnDefinitions[2].Width = new GridLength(0);
            grdLeft.RowDefinitions[2].Height = new GridLength(0);
        }
        else
        {
            double mWidth = grdMain.ColumnDefinitions.Sum(c => c.ActualWidth);
            double lHeight = grdLeft.RowDefinitions.Sum(r => r.ActualHeight);
            grdMain.ColumnDefinitions[2].Width = new GridLength(mWidth / 2 - 2);
            grdLeft.RowDefinitions[2].Height = new GridLength(lHeight / 3 - 2);
        }
        ismax1 = !ismax1;
    }

    bool ismax2 = false;
    private void btnPanelMax2_Click(object sender, RoutedEventArgs e)
    {
        double lHeight = grdLeft.RowDefinitions.Sum(r => r.ActualHeight);
        if (!ismax2)
        {
            grdMain.ColumnDefinitions[2].Width = new GridLength(0);
            grdLeft.RowDefinitions[2].Height = new GridLength(lHeight);
        }
        else
        {
            double mWidth = grdMain.ColumnDefinitions.Sum(c => c.ActualWidth);
            grdMain.ColumnDefinitions[2].Width = new GridLength(mWidth / 2 - 2);
            grdLeft.RowDefinitions[2].Height = new GridLength(lHeight / 3 - 2);
        }
        ismax2 = !ismax2;
    }

    bool ismax3 = false;
    private void btnPanelMax3_Click(object sender, RoutedEventArgs e)
    {
        double mWidth = grdMain.ColumnDefinitions.Sum(c => c.ActualWidth);
        if (!ismax3)
            grdMain.ColumnDefinitions[2].Width = new GridLength(mWidth);
        else
            grdMain.ColumnDefinitions[2].Width = new GridLength(mWidth / 2 - 2);
        ismax3 = !ismax3;
    }
    #endregion

    private void labStatusFlag_Click(object sender, MouseButtonEventArgs e)
    {
        ShowLogWindow();
    }

    private void labRecontent_Click(object sender, MouseButtonEventArgs e)
    {
        try
        {
            _StopScan = true;
            var comdLst = Data.GetPorts();
            ComInputMessage.Show(
                msg: LocalizationManager.Instance.Translate("请输入设备信息"),
                comdLst,
                mainPanel: this,
                host: MainWindow.Instance);
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    #region Pause/Restart
    private void btnPause_Click(object sender, RoutedEventArgs e)
    {
        var btn = (Button)sender;
        var flag = btn.Tag?.ToString();
        if (flag == "0")
        {
            Data?.Pause();
            imgPause.Visibility = Visibility.Collapsed;
            imgRestart.Visibility = Visibility.Visible;
            btn.Tag = "1";
        }
        else
        {
            Data?.Restart();
            imgPause.Visibility = Visibility.Visible;
            imgRestart.Visibility = Visibility.Collapsed;
            btn.Tag = "0";
        }
        UpdatePauseToolTip();
    }
    #endregion

    private void btnUpdateScend_Click(object sender, RoutedEventArgs e)
    {
        if (!int.TryParse(numSec.Text, out int sec)) sec = 0;
        if (!int.TryParse(numMinute.Text, out int min)) min = 0;
        if (!int.TryParse(numHour.Text, out int hour)) hour = 0;

        Config.Cfg.OnePacketTimeSecond = sec;
        Config.Cfg.OnePacketTimeminute = min;
        Config.Cfg.OnePacketTimeHour = hour;
        Data.UpdateOnePacketTimeSecond();

        // Brief status message instead of blocking dialog
        var prev = txtStatus.Text;
        txtStatus.Text = LocalizationManager.Instance.Translate("设置成功");
        var timer = new System.Windows.Threading.DispatcherTimer
        {
            Interval = TimeSpan.FromSeconds(2)
        };
        timer.Tick += (s, _) => { timer.Stop(); txtStatus.Text = prev; };
        timer.Start();
    }

    private void DevLabel_PointerPressed(object sender, MouseButtonEventArgs e)
    {
        e.Handled = true;
    }

    public void ShowMsg(string msg)
    {
        if (Dispatcher.CheckAccess())
            Message.Show(msg);
        else
            Dispatcher.Invoke(() => Message.Show(msg));
    }
}
