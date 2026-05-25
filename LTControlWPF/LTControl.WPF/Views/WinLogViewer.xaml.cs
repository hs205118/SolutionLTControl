using LTCore;
using System.Windows;

namespace LTControl.Views;

public partial class WinLogViewer : Window
{
    public static WinLogViewer Instance { get; private set; } = null!;

    public WinLogViewer()
    {
        InitializeComponent();
        Instance = this;
    }

    public void Log(EnumMessageType eType, string strLog)
    {
        Dispatcher.BeginInvoke(() =>
        {
            txtLog.Text += $"[{eType}] {strLog}\r\n";
            txtLog.ScrollToEnd();
        });
    }

    private void btnClose_Click(object sender, RoutedEventArgs e) => Hide();

    private void Window_Closing(object sender, System.ComponentModel.CancelEventArgs e)
    {
        e.Cancel = true;
        Hide();
    }
}
