// 修改时间：2026-05-28  修改原因：新增服务器设置窗口，通过主页按钮隐藏触发（10次/10秒）
using LTBLL.Utils;
using System.Windows;

namespace LTControl.Views;

public partial class ServerSettingsWindow : Window
{
    public ServerSettingsWindow()
    {
        InitializeComponent();
        txtServerUrl.Text = Config.Cfg.ServerUrl;
    }

    private void btnSave_Click(object sender, RoutedEventArgs e)
    {
        var url = txtServerUrl.Text.Trim().TrimEnd('/');
        if (string.IsNullOrWhiteSpace(url))
        {
            MessageBox.Show("请输入服务器地址。", "提示", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }
        Config.Cfg.ServerUrl = url;
        Config.Cfg.DashboardUrl = $"{url}/api/dashboard/board";
        Config.ConfigAll();
        MessageBox.Show($"服务器地址已保存：{url}", "保存成功", MessageBoxButton.OK, MessageBoxImage.Information);
        DialogResult = true;
        Close();
    }

    private void btnCancel_Click(object sender, RoutedEventArgs e)
    {
        DialogResult = false;
        Close();
    }
}
