using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Windows;
using System.Windows.Controls;

namespace LTControl.Views;

public partial class UserInfoPanel : UserControl
{
    private readonly SessionService _sessionService = new SessionService();

    public UserInfoPanel()
    {
        InitializeComponent();
    }

    private void UserInfoPanel_Loaded(object sender, RoutedEventArgs e)
    {
        SessionService.LoginStateChanged += OnLoginStateChanged;
        RefreshStatus();
    }

    private void UserInfoPanel_Unloaded(object sender, RoutedEventArgs e)
    {
        SessionService.LoginStateChanged -= OnLoginStateChanged;
    }

    private void OnLoginStateChanged(object? sender, EventArgs e)
    {
        Dispatcher.BeginInvoke(RefreshStatus);
    }

    private void RefreshStatus()
    {
        var loggedIn = _sessionService.IsLoggedIn;
        // 修改时间：2026-06-15  修改原因：隐藏服务器地址显示

        btnLogout.IsEnabled = loggedIn;
        btnLogout.Visibility = loggedIn ? Visibility.Visible : Visibility.Collapsed;
        btnOpenLogin.Content = "登录";
        btnOpenLogin.Visibility = loggedIn ? Visibility.Collapsed : Visibility.Visible;

        if (loggedIn)
        {
            var name = Config.Cfg.UserName ?? string.Empty;
            var code = Config.Cfg.UserCode ?? string.Empty;
            txtUserNameDisplay.Text = string.IsNullOrWhiteSpace(name) ? code : name;
            txtUserCodeDisplay.Text = $"账号：{code}";
            txtDisplayName.Text = string.IsNullOrWhiteSpace(name) ? code : name;
            txtLoginStatus.Text = "状态：已登录";
            txtAvatar.Text = (name.Length > 0 ? name[0] : (code.Length > 0 ? code[0] : 'U')).ToString().ToUpper();
        }
        else
        {
            txtUserNameDisplay.Text = "尚未登录";
            txtUserCodeDisplay.Text = "登录后可同步设备与查看云端数据";
            txtDisplayName.Text = "--";
            txtLoginStatus.Text = "状态：未登录";
            txtAvatar.Text = "U";
        }
    }

    private void btnLogout_Click(object sender, RoutedEventArgs e)
    {
        _sessionService.Logout();
        RefreshStatus();
    }

    private void btnOpenLogin_Click(object sender, RoutedEventArgs e)
    {
        var win = new LoginWindow { Owner = MainWindow.Instance };
        win.ShowDialog();
        RefreshStatus();
    }
}
