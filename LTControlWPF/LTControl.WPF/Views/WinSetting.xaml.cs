using LTBLL;
using LTBLL.Utils;
using LTControl.Views;
using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace LTControl;

public partial class WinSetting : Window
{
    private bool _InitFinish = false;
    private bool _PasswordVerifyPassed = false;
    private readonly ObservableCollection<DevConfigModel> _alarmDisplayDevices = new();
    private readonly ObservableCollection<DevConfigModel> _ignoreDisplayDevices = new();

    public SettingModel ViewModel { get; } = new SettingModel();
    public MainPanel? MainPanel { get; set; }

    public WinSetting()
    {
        InitializeComponent();
        DataContext = ViewModel;

        grdDevInfo.ItemsSource = Config.DevList;
        grdAlarmDevInfo.ItemsSource = _alarmDisplayDevices;
        grdIgnoreDevInfo.ItemsSource = _ignoreDisplayDevices;
        txtBaudrate.Text = Config.Cfg.BaudrateArry;
        slider_op.Value = Config.Cfg.Op;
        PathTextBox.Text = Config.Cfg.ExportDir;
        chkAlarmShowAll.IsChecked = Config.Cfg.AlarmSettingsShowAll;
        chkIgnoreShowAll.IsChecked = Config.Cfg.IgnoreSettingsShowAll;
        chkEnableLocalMonitor.IsChecked = Config.Cfg.EnableLocalMonitorDevices;
        chkEnableServerMonitor.IsChecked = Config.Cfg.EnableServerMonitorDevices;
        chkEnableDataSync.IsChecked = Config.Cfg.EnableDataSync;
        chkEnableServerMonitor.Visibility = string.IsNullOrWhiteSpace(Config.Cfg.UserToken)
            ? Visibility.Collapsed
            : Visibility.Visible;
        txtRemoteLoginHint.Visibility = string.IsNullOrWhiteSpace(Config.Cfg.UserToken)
            ? Visibility.Visible
            : Visibility.Collapsed;

        // Language columns
        grdAlarmDevInfo.Columns[0].Visibility = Config.Cfg.CurrLanguage.Code == "zh"
            ? Visibility.Visible : Visibility.Collapsed;
        grdAlarmDevInfo.Columns[1].Visibility = Config.Cfg.CurrLanguage.Code != "zh"
            ? Visibility.Visible : Visibility.Collapsed;
        grdIgnoreDevInfo.Columns[0].Visibility = Config.Cfg.CurrLanguage.Code == "zh"
            ? Visibility.Visible : Visibility.Collapsed;
        grdIgnoreDevInfo.Columns[1].Visibility = Config.Cfg.CurrLanguage.Code != "zh"
            ? Visibility.Visible : Visibility.Collapsed;

        _InitFinish = true;
        RefreshAlarmDeviceList();
        RefreshIgnoreDeviceList();
    }

    private void DataConfigTab_PreviewMouseDown(object sender, MouseButtonEventArgs e)
    {
        if (_PasswordVerifyPassed) return;

        e.Handled = true;
        var dlg = new InputPassword { Owner = this };
        if (dlg.ShowDialog() == true)
        {
            _PasswordVerifyPassed = true;
            CurTableControl.SelectedItem = DataConfigTab;
        }
    }

    private void btnAddDev_Click(object sender, RoutedEventArgs e)
    {
        Config.DevList.Insert(0, new DevConfigModel());
        WriteDevConfig();
        RefreshAlarmDeviceList();
        RefreshIgnoreDeviceList();
    }

    private void btnDelDev_Click(object sender, RoutedEventArgs e)
    {
        var dev = grdDevInfo.SelectedItem as DevConfigModel;
        if (dev == null) return;

        Message.Show(
            LocalizationManager.Instance.Translate("确认删除设备", dev.DevName),
            LocalizationManager.Instance.Translate("删除"),
            this, MessageType.Question,
            () =>
            {
                Config.DevList.Remove(dev);
                WriteDevConfig();
                RefreshAlarmDeviceList();
                RefreshIgnoreDeviceList();
            });
    }

    private void grdDevInfo_CellEditEnded(object sender, DataGridCellEditEndingEventArgs e)
    {
        WriteDevConfig();
        RefreshAlarmDeviceList();
        RefreshIgnoreDeviceList();
    }

    private void btnClose_Click(object sender, RoutedEventArgs e) => Close();

    private void Window_Closing(object sender, System.ComponentModel.CancelEventArgs e)
    {
        Config.Cfg.BaudrateArry = txtBaudrate.Text;
        Config.WriteDevConfig();
        Config.ConfigAll();
    }

    private void btnUnitEditor_Click(object sender, RoutedEventArgs e)
    {
        var tmpUnit = (sender as Button)?.Tag as DevConfigModel;
        if (tmpUnit == null) return;
        var winDevConfig = new WinDevConfig { Owner = this };
        winDevConfig.grdUnitInfo.ItemsSource = tmpUnit.UnitLst;
        winDevConfig.ShowDialog();
    }

    private void btnBackScan_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFileDialog
        {
            Filter = "Image Files|*.jpg;*.jpeg;*.png;*.bmp",
            Title = LocalizationManager.Instance.Translate("请选择文件夹")
        };
        if (dlg.ShowDialog(this) == true)
        {
            string tagPath = Config.BackImage;
            try
            {
                System.IO.File.Copy(dlg.FileName, tagPath, true);
                MainWindow.Instance?.SetBackGround();
            }
            catch (Exception ex)
            {
                Message.Show(ex.Message, host: this);
            }
        }
    }

    private void btnBackClear_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            slider_op.Value = 255;
            System.IO.File.Delete(Config.BackImage);
            MainWindow.Instance?.SetBackGround();
        }
        catch { }
    }

    private void slider_op_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        Config.Cfg.Op = (byte)slider_op.Value;
        MainWindow.Instance?.SetBackGround();
        ConfigAll();
    }

    // 修改时间：2026-06-15  修改原因：连续点击"设置"标题10次（5秒内）触发服务器设置窗口
    private int _titleClickCount = 0;
    private DateTime _lastTitleClick = DateTime.MinValue;

    private void TextBlock_PointerPressed(object sender, MouseButtonEventArgs e)
    {
        var now = DateTime.Now;
        if ((now - _lastTitleClick).TotalSeconds > 5)
            _titleClickCount = 0;
        _lastTitleClick = now;
        _titleClickCount++;

        if (_titleClickCount >= 10)
        {
            _titleClickCount = 0;
            var win = new ServerSettingsWindow { Owner = this };
            win.ShowDialog();
        }
    }

    private void btnSelectSaveDirClick(object sender, RoutedEventArgs e)
    {
        using var dialog = new System.Windows.Forms.FolderBrowserDialog
        {
            Description = LocalizationManager.Instance.Translate("请选择文件夹")
        };
        if (dialog.ShowDialog() == System.Windows.Forms.DialogResult.OK)
        {
            PathTextBox.Text = dialog.SelectedPath;
            Config.Cfg.ExportDir = dialog.SelectedPath;
            ConfigAll();
        }
    }

    private void AlarmFilter_Changed(object sender, RoutedEventArgs e)
    {
        if (!_InitFinish) return;
        Config.Cfg.AlarmSettingsShowAll = chkAlarmShowAll.IsChecked == true;
        ConfigAll();
        RefreshAlarmDeviceList();
    }

    private void IgnoreFilter_Changed(object sender, RoutedEventArgs e)
    {
        if (!_InitFinish) return;
        Config.Cfg.IgnoreSettingsShowAll = chkIgnoreShowAll.IsChecked == true;
        ConfigAll();
        RefreshIgnoreDeviceList();
    }

    private void AlarmSearch_TextChanged(object sender, TextChangedEventArgs e)
    {
        if (!_InitFinish) return;
        RefreshAlarmDeviceList();
    }

    private void IgnoreSearch_TextChanged(object sender, TextChangedEventArgs e)
    {
        if (!_InitFinish) return;
        RefreshIgnoreDeviceList();
    }

    private void FeatureSetting_Changed(object sender, RoutedEventArgs e)
    {
        if (!_InitFinish) return;

        if (!string.IsNullOrWhiteSpace(Config.Cfg.UserToken))
        {
            Config.Cfg.EnableServerMonitorDevices = chkEnableServerMonitor.IsChecked == true;
        }

        Config.Cfg.EnableLocalMonitorDevices = chkEnableLocalMonitor.IsChecked == true;
        Config.Cfg.EnableDataSync = chkEnableDataSync.IsChecked == true;
        ConfigAll();
    }

    private void RefreshAlarmDeviceList()
    {
        RefreshDeviceList(
            _alarmDisplayDevices,
            Config.Cfg.AlarmSettingsShowAll,
            txtAlarmSearch?.Text);
    }

    private void RefreshIgnoreDeviceList()
    {
        RefreshDeviceList(
            _ignoreDisplayDevices,
            Config.Cfg.IgnoreSettingsShowAll,
            txtIgnoreSearch?.Text);
    }

    private void RefreshDeviceList(
        ObservableCollection<DevConfigModel> target,
        bool showAll,
        string? searchText)
    {
        var visibleCodes = GetVisibleDeviceCodes();
        var query = (searchText ?? string.Empty).Trim();
        var rows = Config.DevList
            .Where(dev => showAll || visibleCodes.Contains(dev.Code))
            .Where(dev => MatchesSearch(dev, query))
            .OrderBy(dev => showAll || visibleCodes.Contains(dev.Code) ? 0 : 1)
            .ThenBy(dev => dev.Code)
            .ToList();

        target.Clear();
        foreach (var row in rows)
        {
            target.Add(row);
        }
    }

    private HashSet<byte> GetVisibleDeviceCodes()
    {
        var result = new HashSet<byte>(MainPanelModel.GetCurrDevCodeSet());
        try
        {
            if (MainPanel != null)
            {
                foreach (var code in MainPanel.Data.GetDisplayedDeviceCodes())
                {
                    result.Add(code);
                }
            }
        }
        catch
        {
            // The settings page can still work before the main data panel is fully initialized.
        }
        return result;
    }

    private static bool MatchesSearch(DevConfigModel dev, string query)
    {
        if (string.IsNullOrWhiteSpace(query))
        {
            return true;
        }

        return dev.DevName.Contains(query, StringComparison.OrdinalIgnoreCase)
            || dev.DevName2.Contains(query, StringComparison.OrdinalIgnoreCase)
            || dev.Code.ToString().Contains(query, StringComparison.OrdinalIgnoreCase)
            || ("0x" + dev.Code.ToString("X2")).Contains(query, StringComparison.OrdinalIgnoreCase);
    }

    private void ColorCell_Click(object sender, MouseButtonEventArgs e)
    {
        var border = sender as Border;
        if (border == null) return;
        var dev = border.DataContext as DevConfigModel;
        if (dev == null) return;
        var colorPropName = border.Tag?.ToString();
        if (colorPropName == null) return;

        var dlg = new System.Windows.Forms.ColorDialog();
        if (dlg.ShowDialog() == System.Windows.Forms.DialogResult.OK)
        {
            var color = dlg.Color;
            string hex = $"#{color.R:X2}{color.G:X2}{color.B:X2}";
            if (colorPropName == "MaxAlarmColor")
                dev.MaxAlarmColor = hex;
            else if (colorPropName == "MinAlarmColor")
                dev.MinAlarmColor = hex;
            WriteDevConfig();
        }
    }

    private void NotificationShow(string strMsg)
    {
        txtSaveStatus.Text = strMsg;
    }

    private void ConfigAll()
    {
        bool bSuccess = Config.ConfigAll();
        if (!_InitFinish) return;
        NotificationShow(bSuccess
            ? LocalizationManager.Instance.Translate("设置成功")
            : LocalizationManager.Instance.Translate("设置失败"));
    }

    private void WriteDevConfig()
    {
        bool bSuccess = Config.WriteDevConfig();
        if (!_InitFinish) return;
        NotificationShow(bSuccess
            ? LocalizationManager.Instance.Translate("设置成功")
            : LocalizationManager.Instance.Translate("设置失败"));
    }
}
