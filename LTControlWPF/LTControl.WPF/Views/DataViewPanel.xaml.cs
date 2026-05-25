using LTBLL;
using LTBLL.DataSave;
using LTBLL.Utils;
using System;
using System.IO;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;

namespace LTControl.Views;

public partial class DataViewPanel : UserControl
{
    private DispatcherTimer? _toastTimer;

    public DataViewPanel()
    {
        InitializeComponent();
        DataContext = Data;
    }

    private static readonly DependencyProperty DataProperty =
        DependencyProperty.Register(nameof(Data), typeof(DataViewPanelModel), typeof(DataViewPanel),
            new PropertyMetadata(new DataViewPanelModel()));

    public DataViewPanelModel Data
    {
        get => (DataViewPanelModel)GetValue(DataProperty);
        set => SetValue(DataProperty, value);
    }

    private void UserControl_Loaded(object sender, RoutedEventArgs e) { }

    private void UserControl_IsVisibleChanged(object sender, DependencyPropertyChangedEventArgs e)
    {
        if ((bool)e.NewValue)
        {
            // Only reset inputs (not query data) — IniteDataUI() is called from the caller before making visible
            ResetInputs();
        }
    }

    private void btnQuery_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            panel_mask.Visibility = Visibility.Visible;
            Data.Query(dt_From.SelectedDate, dt_To.SelectedDate, txtMain.Text);
            NotificationShow("查询成功");
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
        finally
        {
            panel_mask.Visibility = Visibility.Collapsed;
        }
    }

    private void btnReset_Click(object sender, RoutedEventArgs e) => Reset();

    private void Reset()
    {
        ResetInputs();
        try
        {
            Data.Query(null, null, "");
        }
        catch { /* dsWD may not be initialized yet */ }
    }

    private void ResetInputs()
    {
        dt_From.SelectedDate = null;
        dt_To.SelectedDate = null;
        txtMain.Text = "";
    }

    private void btnManage_Click(object sender, RoutedEventArgs e)
    {
        OpenDir(Config.DBDir());
    }

    private void OpenDir(string strDir)
    {
        try
        {
            if (Directory.Exists(strDir))
                System.Diagnostics.Process.Start("explorer.exe", strDir);
            else
                Message.Show(LocalizationManager.Instance.Translate("目录不存在"));
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
        }
    }

    private void NotificationShow(string strMsg)
    {
        toastText.Text = LocalizationManager.Instance.Translate(strMsg);
        toastBorder.Visibility = Visibility.Visible;
        _toastTimer?.Stop();
        _toastTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(2500) };
        _toastTimer.Tick += (s, e) =>
        {
            _toastTimer!.Stop();
            toastBorder.Visibility = Visibility.Collapsed;
        };
        _toastTimer.Start();
    }

    private readonly DataExportManager _DataExportManager = new DataExportManager();

    private void btnExport_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            panel_mask.Visibility = Visibility.Visible;

            bool bSetPath = false;
            if (string.IsNullOrEmpty(Config.Cfg.ExportDir))
            {
                bSetPath = true;
            }
            else if (!Directory.Exists(Config.Cfg.ExportDir))
            {
                try { Directory.CreateDirectory(Config.Cfg.ExportDir); }
                catch { Config.Cfg.ExportDir = ""; bSetPath = true; }
            }

            if (bSetPath)
            {
                var ws = new WinSetting { Owner = MainWindow.Instance };
                ws.ShowDialog();
                if (string.IsNullOrEmpty(Config.Cfg.ExportDir))
                {
                    panel_mask.Visibility = Visibility.Collapsed;
                    return;
                }
            }

            DateTime? dtFrom = dt_From.SelectedDate;
            DateTime? dtTo = dt_To.SelectedDate;
            string strTextMain = txtMain.Text ?? "";

            var th = new Thread(() =>
            {
                try
                {
                    string strSubDir = Config.Cfg.ExportDir;
                    string strMsg = _DataExportManager.ExportSignalFile(dtFrom, dtTo, strTextMain,
                        strSubDir, MainPanelModel.GetCurrDevIdList());
                    Dispatcher.BeginInvoke(() =>
                    {
                        panel_mask.Visibility = Visibility.Collapsed;
                        if (!string.IsNullOrEmpty(strMsg))
                        {
                            Message.Show(strMsg);
                            return;
                        }
                        NotificationShow("导出成功");
                        OpenDir(strSubDir);
                    });
                }
                catch { }
                finally
                {
                    Dispatcher.BeginInvoke(() => panel_mask.Visibility = Visibility.Collapsed);
                }
            });
            th.IsBackground = true;
            th.Start();
        }
        catch (Exception ex)
        {
            panel_mask.Visibility = Visibility.Collapsed;
            Message.Show(ex.Message);
        }
    }
}
