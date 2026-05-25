using LTBLL.Models;
using System.Windows;

namespace LTControl.Views;

public partial class LocalDirectDeviceDialog : Window
{
    public string DeviceName { get; private set; } = string.Empty;

    public LocalDirectDeviceDialog()
    {
        InitializeComponent();
    }

    public static bool TryShow(Window owner, LocalDirectDeviceConfig? existing, out string name)
    {
        name = string.Empty;

        var dialog = new LocalDirectDeviceDialog
        {
            Owner = owner,
            Title = existing == null ? "添加看板设备" : "编辑看板设备"
        };

        if (existing != null)
        {
            dialog.txtName.Text = existing.DisplayName;
        }

        if (dialog.ShowDialog() != true)
        {
            return false;
        }

        name = dialog.DeviceName;
        return true;
    }

    private void btnOk_Click(object sender, RoutedEventArgs e)
    {
        DeviceName = txtName.Text.Trim();
        if (string.IsNullOrWhiteSpace(DeviceName))
        {
            MessageBox.Show(this, "请输入设备名称", "提示", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }

        DialogResult = true;
        Close();
    }

    private void btnCancel_Click(object sender, RoutedEventArgs e)
    {
        DialogResult = false;
        Close();
    }
}
