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
        txtUserCode.Text = string.IsNullOrWhiteSpace(Config.Cfg.UserCode) ? Config.Cfg.SavedUserCode : Config.Cfg.UserCode;
        txtUserName.Text = Config.Cfg.UserName;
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
                Message.Show("服务器地址未配置，请先打开服务器设置。");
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

            // 修改时间：2026-06-01  修改原因：登录成功后保存受保护凭据，用于 token 过期时静默续签
            _sessionService.SaveLogin(result.Token, result.UserCode, result.UserName, server, plainPassword: pwd);
            LoginSuccess = true;
            DialogResult = true;
            Close();
        }
        catch (Exception ex)
        {
            Message.Show($"登录异常：{ex.Message}");
        }
    }

    private async void btnRegister_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            var server = Config.Cfg.ServerUrl.Trim();
            var userCode = txtUserCode.Text.Trim();
            var userName = txtUserName.Text.Trim();
            var pwd = txtPassword.Password;
            if (string.IsNullOrWhiteSpace(server))
            {
                Message.Show("服务器地址未配置，请先打开服务器设置。");
                return;
            }
            if (string.IsNullOrWhiteSpace(userCode) || string.IsNullOrWhiteSpace(pwd))
            {
                Message.Show("请输入账号和密码");
                return;
            }
            if (string.IsNullOrWhiteSpace(userName))
            {
                userName = userCode;
            }

            var result = await _authService.RegisterAsync(server, userCode, userName, string.Empty, pwd);
            if (!result.Success)
            {
                Message.Show($"注册失败：{result.Message}");
                return;
            }
            Message.Show("注册成功，请点击登录");
        }
        catch (Exception ex)
        {
            Message.Show($"注册异常：{ex.Message}");
        }
    }

    private void btnCancel_Click(object sender, RoutedEventArgs e)
    {
        DialogResult = false;
        Close();
    }
}
