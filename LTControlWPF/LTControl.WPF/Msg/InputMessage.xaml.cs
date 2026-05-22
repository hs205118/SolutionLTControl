using LTBLL;
using LTBLL.Utils;
using LTControl.Views;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;

namespace LTControl;

public partial class InputMessage : Window
{
    public InputMessage()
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

    public Views.MainPanel? MainPanel { get; set; }
    public Action<string, int, string>? DoOK;
    public Action? DoCancel;

    public static void Show(string msg, List<string>? comList, Views.MainPanel? mainPanel,
        Window? host = null, Action<string, int, string>? doOk = null, Action? doCancel = null)
    {
        var message = new InputMessage();
        message.txtErr.Visibility = Visibility.Collapsed;
        message.cbxCom.ItemsSource = comList;
        message.txtMsg.Text = msg;
        message.MainPanel = mainPanel;
        message.DoOK = doOk;
        message.DoCancel = doCancel;
        var owner = host ?? MainWindow.Instance;
        if (owner != null) message.Owner = owner;
        message.ShowDialog();
    }

    private bool isSending = false;

    private void btnOK_Click(object sender, RoutedEventArgs e)
    {
        if (isSending)
        {
            Message.Show(LocalizationManager.Instance.Translate("正在发送中，请稍后"), host: this);
            return;
        }
        try
        {
            if (cbxCom.SelectedItem == null || string.IsNullOrEmpty(cbxCom.SelectedItem.ToString()))
            {
                ShowErr("请选择端口");
                return;
            }
            if (!int.TryParse(txtBaudRate.Text, out int baud))
            {
                ShowErr("请输入正确的参数");
                return;
            }
            string errorStr = "";
            if (LTCore.Manage.VerifyData(txtInput.Text, ref errorStr))
            {
                if (MainPanel?.Data == null)
                {
                    ShowErr("主面板尚未初始化");
                    return;
                }

                txtErr.Visibility = Visibility.Collapsed;
                isSending = true;
                btnOK.IsEnabled = false;
                MainPanel.Data.SendMessage(cbxCom.SelectedItem.ToString()!, baud, txtInput.Text, (r, m) =>
                {
                    Dispatcher.BeginInvoke(() =>
                    {
                        txtErr.Text = LocalizationManager.Instance.Translate(m);
                        txtErr.Visibility = Visibility.Visible;
                        isSending = false;
                        btnOK.IsEnabled = true;
                    });
                });
            }
            else
            {
                ShowErr(errorStr);
            }
        }
        catch (Exception ex)
        {
            ShowErr(ex.Message);
        }
    }

    private void ShowErr(string msg)
    {
        txtErr.Text = LocalizationManager.Instance.Translate(msg);
        txtErr.Visibility = Visibility.Visible;
    }

    private void txtInput_TextChanged(object sender, TextChangedEventArgs e)
        => txtErr.Visibility = Visibility.Collapsed;

    private void btnClose_Click(object sender, RoutedEventArgs e)
    {
        DoCancel?.Invoke();
        Close();
    }

    private void ddl_Rate_Click(object sender, RoutedEventArgs e)
    {
        // open the combo dropdown
        txtBaudRate.IsDropDownOpen = true;
    }
}
