// 修改时间：2026-05-28  修改原因：移除登录窗口中的服务器地址字段，改为直接读取配置文件
using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Windows;

namespace LTControl.Views;

public partial class LoginWindow : Window
{
    private readonly AuthService _authService = new AuthService();
    private readonly SessionService _sessionService = new SessionService();

    public bool LoginSuccess { get; private set; }

    public LoginWindow()
    {
        InitializeComponent();
        txtUserCode.Text = Config.Cfg.UserCode;
    }

    private async void btnLogin_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            var server = Config.Cfg.ServerUrl.Trim();
            var userCode = txtUserCode.Text.Trim();
            var pwd = txtPassword.Password;
            if (string.IsNullOrWhiteSpace(server))
            {
                Message.Show("服务器地址未配置，请先通过主页连击10次打开服务器设置");
                return;
            }
            if (string.IsNullOrWhiteSpace(userCode) || string.IsNullOrWhiteSpace(pwd))
            {
                Message.Show("请输入账号和密码");
                return;
            }

            var result = await _authService.LoginAsync(server, userCode, pwd);
            if (!result.Success)
            {
                Message.Show($"登录失败：{result.Message}");
                return;
            }

            _sessionService.SaveLogin(result.Token, result.UserCode, result.UserName, server);
            LoginSuccess = true;
            DialogResult = true;
            Close();
        }
        catch (Exception ex)
        {
            Message.Show($"登录异常：{ex.Message}");
        }
    }

    private void btnCancel_Click(object sender, RoutedEventArgs e)
    {
        DialogResult = false;
        Close();
    }
}
