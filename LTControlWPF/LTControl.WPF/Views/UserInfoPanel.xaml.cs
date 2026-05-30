// 修改时间：2026-05-28  修改原因：简化用户信息面板，只显示账号基础信息和退出登录
using LTBLL.Services;
using LTBLL.Utils;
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

    private void OnLoginStateChanged(object? sender, System.EventArgs e)
    {
        Dispatcher.BeginInvoke(RefreshStatus);
    }

    private void RefreshStatus()
    {
        if (_sessionService.IsLoggedIn)
        {
            pnlLoggedIn.Visibility    = Visibility.Visible;
            pnlNotLoggedIn.Visibility = Visibility.Collapsed;

            var name = Config.Cfg.UserName ?? string.Empty;
            var code = Config.Cfg.UserCode ?? string.Empty;
            txtUserNameDisplay.Text = string.IsNullOrWhiteSpace(name) ? code : name;
            txtUserCodeDisplay.Text = code;
            txtAvatar.Text          = (name.Length > 0 ? name[0] : (code.Length > 0 ? code[0] : 'U')).ToString().ToUpper();
        }
        else
        {
            pnlLoggedIn.Visibility    = Visibility.Collapsed;
            pnlNotLoggedIn.Visibility = Visibility.Visible;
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