// 修改时间：2026-05-28  修改原因：新增服务器设置窗口，通过主页按钮隐藏触发（10次/10秒）
// 修改时间：2026-06-15  修改原因：新增服务器地址连通性验证功能
using LTBLL.Utils;
using System;
using System.Net.Http;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;

namespace LTControl.Views;

public partial class ServerSettingsWindow : Window
{
    private static readonly HttpClient _httpClient = new HttpClient { Timeout = TimeSpan.FromSeconds(5) };

    public ServerSettingsWindow()
    {
        InitializeComponent();
        txtServerUrl.Text = Config.Cfg.ServerUrl;
    }

    private async void btnValidate_Click(object sender, RoutedEventArgs e)
    {
        var url = txtServerUrl.Text.Trim().TrimEnd('/');
        if (string.IsNullOrWhiteSpace(url))
        {
            txtValidateStatus.Visibility = Visibility.Visible;
            txtValidateStatus.Text = "请先输入服务器地址。";
            txtValidateStatus.Foreground = new SolidColorBrush(Color.FromRgb(0xd9, 0x77, 0x06));
            return;
        }

        btnValidate.IsEnabled = false;
        txtValidateStatus.Visibility = Visibility.Visible;
        txtValidateStatus.Text = "正在验证服务器连通性...";
        txtValidateStatus.Foreground = new SolidColorBrush(Color.FromRgb(0x6b, 0x72, 0x80));

        try
        {
            var response = await _httpClient.GetAsync(url);
            if (response.IsSuccessStatusCode)
            {
                txtValidateStatus.Text = $"验证成功 — 服务器可正常访问 (HTTP {(int)response.StatusCode})";
                txtValidateStatus.Foreground = new SolidColorBrush(Color.FromRgb(0x16, 0xa3, 0x4a));
            }
            else
            {
                txtValidateStatus.Text = $"服务器响应了，但返回状态码 {(int)response.StatusCode}，请检查地址是否正确。";
                txtValidateStatus.Foreground = new SolidColorBrush(Color.FromRgb(0xd9, 0x77, 0x06));
            }
        }
        catch (TaskCanceledException)
        {
            txtValidateStatus.Text = "验证超时 — 服务器无响应，请检查地址和网络连接。";
            txtValidateStatus.Foreground = new SolidColorBrush(Color.FromRgb(0xdc, 0x26, 0x26));
        }
        catch (HttpRequestException ex)
        {
            txtValidateStatus.Text = $"验证失败 — 无法连接到服务器：{ex.Message}";
            txtValidateStatus.Foreground = new SolidColorBrush(Color.FromRgb(0xdc, 0x26, 0x26));
        }
        catch (Exception ex)
        {
            txtValidateStatus.Text = $"验证异常：{ex.Message}";
            txtValidateStatus.Foreground = new SolidColorBrush(Color.FromRgb(0xdc, 0x26, 0x26));
        }
        finally
        {
            btnValidate.IsEnabled = true;
        }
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
