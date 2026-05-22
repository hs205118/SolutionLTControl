using LTBLL;
using LTBLL.Utils;
using LTControl.Views;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Windows;
using System.Windows.Threading;

namespace LTControl;

public partial class ComInputMessage : Window
{
    private bool _IsConnecting = false;
    private bool bStop = true;
    private string? _statusKey = "就绪";
    private string? _statusRawText;

    public ComInputMessage()
    {
        InitializeComponent();
        DataContext = new BaseModel();
        LocalizationManager.Instance.PropertyChanged += LocalizationChanged;
        Closed += (_, _) => LocalizationManager.Instance.PropertyChanged -= LocalizationChanged;

        var tmpList = Config.Cfg.BaudrateArry
            .Split(';', StringSplitOptions.RemoveEmptyEntries)
            .Select(s => int.TryParse(s, out int v) ? v : 0)
            .Where(v => v > 0)
            .ToList();

        txtBaudRate.ItemsSource = tmpList;
        txtBaudRate.Text = "2400";
    }

    public MainPanel? MainPanel { get; set; }
    public Action<string, int, string>? DoOK;
    public Action? DoCancel;

    public static void Show(string msg, List<string>? comList, MainPanel? mainPanel,
        Window? host = null, Action<string, int, string>? doOk = null, Action? doCancel = null)
    {
        var message = new ComInputMessage();
        message.cbxCom.ItemsSource = comList;
        message.txtMsg.Text = msg;
        message.MainPanel = mainPanel;
        message.DoOK = doOk;
        message.DoCancel = doCancel;
        message.ShowStatusKey("就绪");
        var owner = host ?? MainWindow.Instance;
        if (owner != null) message.Owner = owner;
        message.ShowDialog();
    }

    private void ShowStatusKey(string key)
    {
        _statusKey = key;
        _statusRawText = null;
        SetStatusText(LocalizationManager.Instance.Translate(key));
    }

    private void ShowStatusText(string text)
    {
        _statusRawText = text;
        _statusKey = null;
        SetStatusText(text);
    }

    private void SetStatusText(string text)
    {
        if (Dispatcher.CheckAccess())
            txtStatus.Text = text;
        else
            Dispatcher.BeginInvoke(() => txtStatus.Text = text);
    }

    private void LocalizationChanged(object? sender, PropertyChangedEventArgs e)
    {
        btnOK.Content = LocalizationManager.Instance.Translate(_IsConnecting ? "取消" : "连接");

        if (_statusKey != null)
            SetStatusText(LocalizationManager.Instance.Translate(_statusKey));
        else if (_statusRawText != null)
            SetStatusText(_statusRawText);
    }

    private void btnOK_Click(object sender, RoutedEventArgs e)
    {
        if (_IsConnecting)
        {
            bStop = true;
            ShowStatusKey("取消中");
            btnOK.IsEnabled = false;
            return;
        }

        if (MainPanel?.Data == null)
        {
            ShowStatusKey("主面板尚未初始化");
            return;
        }

        if (cbxCom.SelectedItem == null || string.IsNullOrEmpty(cbxCom.SelectedItem.ToString()))
        {
            ShowStatusKey("请选择端口");
            return;
        }
        if (!int.TryParse(txtBaudRate.Text, out int baud))
        {
            ShowStatusKey("请输入正确的参数");
            return;
        }

        DoConntUIConfig(true);
        bStop = false;
        ShowStatusKey("当前正在连接");

        MainPanel.Data.ManualConnect(
            cbxCom.SelectedItem.ToString()!, baud,
            () => bStop,
            (success) =>
            {
                Dispatcher.BeginInvoke(() =>
                {
                    DoConntUIConfig(false);
                    if (success)
                    {
                        DoOK?.Invoke(cbxCom.SelectedItem.ToString()!, baud, string.Empty);
                        ShowStatusKey("连接成功");
                        Close();
                    }
                    else
                    {
                        ShowStatusKey(bStop ? "已取消" : "连接失败");
                    }
                });
            });
    }

    private void btnClose_Click(object sender, RoutedEventArgs e)
    {
        if (_IsConnecting)
        {
            bStop = true;
            ShowStatusKey("请先取消连接");
            btnOK.IsEnabled = false;
            return;
        }

        DoCancel?.Invoke();
        Close();
    }

    private void ddl_Rate_Click(object sender, RoutedEventArgs e)
    {
        txtBaudRate.IsDropDownOpen = true;
    }

    protected override void OnClosing(CancelEventArgs e)
    {
        if (_IsConnecting)
        {
            bStop = true;
            ShowStatusKey("请先取消连接");
            e.Cancel = true;
            return;
        }

        base.OnClosing(e);
    }

    private void DoConntUIConfig(bool isConnecting)
    {
        _IsConnecting = isConnecting;
        cbxCom.IsEnabled = !isConnecting;
        txtBaudRate.IsEnabled = !isConnecting;
        ddl_Rate.IsEnabled = !isConnecting;
        btnOK.Content = LocalizationManager.Instance.Translate(isConnecting ? "取消" : "连接");
        btnOK.IsEnabled = true;
    }
}
