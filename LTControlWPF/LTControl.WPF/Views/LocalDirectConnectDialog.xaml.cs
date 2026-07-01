using System;
using System.IO.Ports;
using System.Linq;
using System.Windows;

namespace LTControl.Views;

public partial class LocalDirectConnectDialog : Window
{
    public string PortName { get; private set; } = string.Empty;
    public int BaudRate { get; private set; } = 2400;

    public LocalDirectConnectDialog()
    {
        InitializeComponent();
        cbxBaud.ItemsSource = new[] { 2400, 4800, 9600, 19200, 38400, 57600, 115200 };
        cbxBaud.Text = "2400";
        RefreshPorts();
    }

    public static bool TryShow(
        Window owner,
        string deviceName,
        string? defaultPort,
        int defaultBaud,
        out string port,
        out int baud)
    {
        port = string.Empty;
        baud = defaultBaud > 0 ? defaultBaud : 2400;

        var dialog = new LocalDirectConnectDialog
        {
            Owner = owner,
            Title = "选择串口并开始本地采集"
        };
        dialog.txtDeviceHint.Text = $"为采集配置「{deviceName}」选择串口并开始接收数据。";
        dialog.cbxBaud.Text = baud.ToString();
        dialog.RefreshPorts(defaultPort);

        if (dialog.ShowDialog() != true)
        {
            return false;
        }

        port = dialog.PortName;
        baud = dialog.BaudRate;
        return true;
    }

    private void RefreshPorts(string? preferredPort = null)
    {
        var ports = SerialPort.GetPortNames().OrderBy(p => p).ToList();
        cbxPort.ItemsSource = ports;

        if (ports.Count == 0)
        {
            return;
        }

        var preferred = !string.IsNullOrWhiteSpace(preferredPort)
            ? ports.FirstOrDefault(p => p.Equals(preferredPort, StringComparison.OrdinalIgnoreCase))
            : null;
        preferred ??= ports.FirstOrDefault(p => p.Equals("COM2", StringComparison.OrdinalIgnoreCase))
            ?? ports[0];
        cbxPort.SelectedItem = preferred;
    }

    private void btnRefreshPorts_Click(object sender, RoutedEventArgs e) => RefreshPorts(cbxPort.SelectedItem?.ToString());

    private void btnOk_Click(object sender, RoutedEventArgs e)
    {
        PortName = cbxPort.SelectedItem?.ToString()?.Trim() ?? string.Empty;
        if (string.IsNullOrWhiteSpace(PortName))
        {
            MessageBox.Show(this, "请选择串口", "提示", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }

        if (!int.TryParse(cbxBaud.Text, out var baud) || baud <= 0)
        {
            MessageBox.Show(this, "请输入有效波特率", "提示", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }

        BaudRate = baud;
        DialogResult = true;
        Close();
    }

    private void btnCancel_Click(object sender, RoutedEventArgs e)
    {
        DialogResult = false;
        Close();
    }
}
