using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Windows;

namespace LTControl.Views;

public partial class RegisterWindow : Window
{
    private readonly AuthService _authService = new AuthService();

    public RegisterWindow()
    {
        InitializeComponent();
    }

    private async void btnRegister_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            var server = Config.Cfg.ServerUrl.Trim();
            var userCode = txtUserCode.Text.Trim();
            var userName = txtUserName.Text.Trim();
            var email = txtEmail.Text.Trim();
            var pwd = txtPassword.Password;
            var confirmPwd = txtConfirmPassword.Password;

            if (string.IsNullOrWhiteSpace(server))
            {
                Message.Show("服务器地址未配置，请先打开服务器设置。");
                return;
            }
            if (string.IsNullOrWhiteSpace(userCode) || string.IsNullOrWhiteSpace(userName) || string.IsNullOrWhiteSpace(pwd))
            {
                Message.Show("请填写账号、姓名和密码");
                return;
            }
            if (pwd.Length < 6)
            {
                Message.Show("密码长度不能少于 6 位");
                return;
            }
            if (pwd != confirmPwd)
            {
                Message.Show("两次输入的密码不一致");
                return;
            }

            var result = await _authService.RegisterAsync(server, userCode, userName, email, pwd);
            if (!result.Success)
            {
                Message.Show($"注册失败：{result.Message}");
                return;
            }

            Message.Show("注册成功，请返回登录");
            Close();
        }
        catch (Exception ex)
        {
            Message.Show($"注册异常：{ex.Message}");
        }
    }

    private void btnBackToLogin_Click(object sender, RoutedEventArgs e)
    {
        Close();
    }
}
