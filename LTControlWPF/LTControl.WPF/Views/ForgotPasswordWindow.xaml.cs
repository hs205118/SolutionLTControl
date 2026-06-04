using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;

namespace LTControl.Views;

public partial class ForgotPasswordWindow : Window
{
    private readonly AuthService _authService = new AuthService();
    private readonly DispatcherTimer _countdownTimer = new();
    private int _countdownSeconds;

    public ForgotPasswordWindow()
    {
        InitializeComponent();
        _countdownTimer.Interval = TimeSpan.FromSeconds(1);
        _countdownTimer.Tick += CountdownTimer_Tick;
    }

    private async void btnSendCode_Click(object sender, RoutedEventArgs e)
    {
        var server = Config.Cfg.ServerUrl.Trim();
        var email = txtEmail.Text.Trim();
        if (string.IsNullOrWhiteSpace(server))
        {
            Message.Show("服务器地址未配置，请先打开服务器设置。");
            return;
        }
        if (string.IsNullOrWhiteSpace(email))
        {
            Message.Show("请输入注册邮箱");
            return;
        }

        btnSendCode.IsEnabled = false;
        try
        {
            var result = await _authService.SendForgotPasswordCodeAsync(server, email);
            if (!result.Success)
            {
                Message.Show(result.Message);
                btnSendCode.IsEnabled = true;
                return;
            }

            Message.Show(result.Message);
            StartCountdown();
        }
        catch (Exception ex)
        {
            Message.Show($"发送失败：{ex.Message}");
            btnSendCode.IsEnabled = true;
        }
    }

    private void StartCountdown()
    {
        _countdownSeconds = 60;
        btnSendCode.Content = $"{_countdownSeconds}s";
        btnSendCode.IsEnabled = false;
        _countdownTimer.Start();
    }

    private void CountdownTimer_Tick(object? sender, EventArgs e)
    {
        _countdownSeconds--;
        if (_countdownSeconds <= 0)
        {
            _countdownTimer.Stop();
            btnSendCode.Content = "发送验证码";
            btnSendCode.IsEnabled = true;
            return;
        }

        btnSendCode.Content = $"{_countdownSeconds}s";
    }

    private async void btnReset_Click(object sender, RoutedEventArgs e)
    {
        var server = Config.Cfg.ServerUrl.Trim();
        var email = txtEmail.Text.Trim();
        var code = txtCode.Text.Trim();
        var newPwd = txtNewPassword.Password;
        var confirmPwd = txtConfirmPassword.Password;

        if (string.IsNullOrWhiteSpace(server))
        {
            Message.Show("服务器地址未配置，请先打开服务器设置。");
            return;
        }
        if (string.IsNullOrWhiteSpace(email) || string.IsNullOrWhiteSpace(code) || string.IsNullOrWhiteSpace(newPwd))
        {
            Message.Show("请填写邮箱、验证码和新密码");
            return;
        }
        if (newPwd.Length < 6)
        {
            Message.Show("密码长度不能少于 6 位");
            return;
        }
        if (newPwd != confirmPwd)
        {
            Message.Show("两次输入的密码不一致");
            return;
        }

        try
        {
            var result = await _authService.ResetPasswordAsync(server, email, code, newPwd);
            Message.Show(result.Success ? result.Message : $"重置失败：{result.Message}");
            if (result.Success)
            {
                Close();
            }
        }
        catch (Exception ex)
        {
            Message.Show($"重置异常：{ex.Message}");
        }
    }

    private void btnBackToLogin_Click(object sender, RoutedEventArgs e)
    {
        Close();
    }

    protected override void OnClosed(EventArgs e)
    {
        _countdownTimer.Stop();
        base.OnClosed(e);
    }
}
