using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Windows;

namespace LTControl.Views
{
    public partial class LoginWindow : Window
    {
        private readonly AuthService _authService = new AuthService();
        private readonly SessionService _sessionService = new SessionService();

        public bool LoginSuccess { get; private set; }

        public LoginWindow()
        {
            InitializeComponent();
            txtServerUrl.Text = Config.Cfg.ServerUrl;
            txtUserCode.Text = Config.Cfg.UserCode;
        }

        private async void btnLogin_Click(object sender, RoutedEventArgs e)
        {
            try
            {
                var server = txtServerUrl.Text.Trim();
                var userCode = txtUserCode.Text.Trim();
                var pwd = txtPassword.Password;
                if (string.IsNullOrWhiteSpace(server) || string.IsNullOrWhiteSpace(userCode) || string.IsNullOrWhiteSpace(pwd))
                {
                    Message.Show("请输入服务器、账号和密码");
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
}
