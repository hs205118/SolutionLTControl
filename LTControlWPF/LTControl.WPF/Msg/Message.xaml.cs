using LTBLL;
using LTControl.Views;
using System;
using System.Windows;

namespace LTControl;

public partial class Message : Window
{
    public Message()
    {
        InitializeComponent();
        DataContext = new BaseModel();
    }

    public Action? DoOK;
    public Action? DoCancel;

    public static void Show(string msg, string title = "提示", Window? host = null,
        MessageType msgType = MessageType.Message, Action? doOk = null, Action? doCancel = null)
    {
        title = LocalizationManager.Instance.Translate(title);
        var message = new Message();
        message.txtMsg.Text = LocalizationManager.Instance.Translate(msg);
        message.txtTitle.Text = title;
        message.btnCancel.Visibility = msgType != MessageType.Message
            ? Visibility.Visible : Visibility.Collapsed;
        message.DoOK = doOk;
        message.DoCancel = doCancel;

        var owner = host ?? MainWindow.Instance;
        if (owner != null && owner.IsLoaded && owner.IsVisible)
            message.Owner = owner;

        message.ShowDialog();
    }

    private void btnOK_Click(object sender, RoutedEventArgs e)
    {
        DoOK?.Invoke();
        Close();
    }

    private void btnCancel_Click(object sender, RoutedEventArgs e)
    {
        DoCancel?.Invoke();
        Close();
    }

    private void btnClose_Click(object sender, RoutedEventArgs e)
    {
        DoCancel?.Invoke();
        Close();
    }
}

public enum MessageType
{
    Message,
    Question
}
