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

    public ComInputMessage()
    {
        InitializeComponent();
        DataContext = new BaseModel();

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
        message.txtStatus.Text = LocalizationManager.Instance.Translate("就绪");
        var owner = host ?? MainWindow.Instance;
        if (owner != null) message.Owner = owner;
        message.ShowDialog();
    }

    private void ShowStatus(string text)
    {
        if (Dispatcher.CheckAccess())
            txtStatus.Text = text;
        else
            Dispatcher.BeginInvoke(() => txtStatus.Text = text);
    }

    private void btnOK_Click(object sender, RoutedEventArgs e)
    {
        if (_IsConnecting)
        {
            bStop = true;
            ShowStatus(LocalizationManager.Instance.Translate("取消中"));
            btnOK.IsEnabled = false;
            return;
        }

        if (MainPanel?.Data == null)
        {
            ShowStatus(LocalizationManager.Instance.Translate("主面板尚未初始化"));
            return;
        }

        if (cbxCom.SelectedItem == null || string.IsNullOrEmpty(cbxCom.SelectedItem.ToString()))
        {
            ShowStatus(LocalizationManager.Instance.Translate("请选择端口"));
            return;
        }
        if (!int.TryParse(txtBaudRate.Text, out int baud))
        {
            ShowStatus(LocalizationManager.Instance.Translate("请输入正确的参数"));
            return;
        }

        DoConntUIConfig(true);
        bStop = false;
        ShowStatus(LocalizationManager.Instance.Translate("连接中..."));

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
                        ShowStatus(LocalizationManager.Instance.Translate("连接成功"));
                        Close();
                    }
                    else
                    {
                        ShowStatus(LocalizationManager.Instance.Translate(
                            bStop ? "已取消" : "连接失败"));
                    }
                });
            });
    }

    private void btnClose_Click(object sender, RoutedEventArgs e)
    {
        if (_IsConnecting)
        {
            bStop = true;
            ShowStatus(LocalizationManager.Instance.Translate("请先取消连接"));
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
            ShowStatus(LocalizationManager.Instance.Translate("请先取消连接"));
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
