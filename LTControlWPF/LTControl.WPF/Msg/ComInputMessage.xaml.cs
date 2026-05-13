using LTBLL;
using LTBLL.Utils;
using LTControl.Views;
using System;
using System.Collections.Generic;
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

    public static void Show(string msg, List<string>? comList, MainPanel? mainPanel,
        Window? host = null)
    {
        var message = new ComInputMessage();
        message.cbxCom.ItemsSource = comList;
        message.txtMsg.Text = msg;
        message.MainPanel = mainPanel;
        message.txtStatus.Text = LocalizationManager.Instance.Translate("就绪");
        var owner = host ?? MainWindow.Instance;
        if (owner != null) message.Owner = owner;
        message.ShowDialog();
    }

    private void ShowStatus(string text) => txtStatus.Text = text;

    private void btnOK_Click(object sender, RoutedEventArgs e)
    {
        if (_IsConnecting)
        {
            bStop = true;
            ShowStatus(LocalizationManager.Instance.Translate("取消中"));
            btnOK.IsEnabled = false;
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

        _IsConnecting = true;
        bStop = false;
        btnOK.Content = LocalizationManager.Instance.Translate("取消");
        ShowStatus(LocalizationManager.Instance.Translate("连接中..."));

        MainPanel?.Data.ManualConnect(
            cbxCom.SelectedItem.ToString()!, baud,
            () => bStop,
            (success) =>
            {
                Dispatcher.BeginInvoke(() =>
                {
                    _IsConnecting = false;
                    btnOK.IsEnabled = true;
                    btnOK.Content = LocalizationManager.Instance.Translate("连接");
                    if (success)
                    {
                        ShowStatus(LocalizationManager.Instance.Translate("连接成功"));
                        Close();
                    }
                    else
                    {
                        ShowStatus(LocalizationManager.Instance.Translate("连接失败"));
                    }
                });
            });
    }

    private void btnClose_Click(object sender, RoutedEventArgs e)
    {
        bStop = true;
        Close();
    }

    private void ddl_Rate_Click(object sender, RoutedEventArgs e)
    {
        txtBaudRate.IsDropDownOpen = true;
    }
}
