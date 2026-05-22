using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Windows;
using System.Windows.Controls;

namespace LTControl.Views
{
    public partial class UserInfoPanel : UserControl
    {
        private readonly AuthService _authService = new AuthService();
        private readonly SessionService _sessionService = new SessionService();

        public UserInfoPanel()
        {
            InitializeComponent();
            txtServerUrl.Text = Config.Cfg.ServerUrl;
            txtUserCode.Text = Config.Cfg.UserCode;
            RefreshStatus();
        }

        private async void btnLogin_Click(object sender, RoutedEventArgs e)
        {
            try
            {
                var serverUrl = txtServerUrl.Text.Trim();
                var userCode = txtUserCode.Text.Trim();
                var pwd = txtPassword.Password;
                if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(userCode) || string.IsNullOrWhiteSpace(pwd))
                {
                    txtStatus.Text = "请输入服务器、账号和密码。";
                    return;
                }

                txtStatus.Text = "正在登录...";
                var result = await _authService.LoginAsync(serverUrl, userCode, pwd);
                if (!result.Success)
                {
                    txtStatus.Text = $"登录失败: {result.Message}";
                    return;
                }
                _sessionService.SaveLogin(result.Token, result.UserCode, result.UserName, serverUrl);
                txtStatus.Text = $"登录成功：{result.UserName} ({result.UserCode})";
                txtPassword.Password = string.Empty;
            }
            catch (Exception ex)
            {
                txtStatus.Text = $"登录异常: {ex.Message}";
            }
        }

        private void btnLogout_Click(object sender, RoutedEventArgs e)
        {
            _sessionService.Logout();
            txtStatus.Text = "已退出登录。";
            RefreshStatus();
        }

        private void btnOpenDashboard_Click(object sender, RoutedEventArgs e)
        {
            var baseUrl = txtServerUrl.Text.Trim();
            if (string.IsNullOrWhiteSpace(baseUrl))
            {
                baseUrl = Config.Cfg.ServerUrl;
            }

            var dashboardUrl = Config.Cfg.DashboardUrl;
            if (string.IsNullOrWhiteSpace(dashboardUrl))
            {
                dashboardUrl = $"{baseUrl.TrimEnd('/')}/api/dashboard/board";
            }
            else if (!dashboardUrl.StartsWith("http://", StringComparison.OrdinalIgnoreCase)
                && !dashboardUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            {
                dashboardUrl = $"{baseUrl.TrimEnd('/')}/{dashboardUrl.TrimStart('/')}";
            }

            Config.Cfg.ServerUrl = baseUrl;
            Config.Cfg.DashboardUrl = dashboardUrl;
            Config.ConfigAll();

            var win = new DashboardWebViewWindow(dashboardUrl)
            {
                Owner = MainWindow.Instance
            };
            win.Show();
            txtStatus.Text = $"已打开看板: {dashboardUrl}";
        }

        private void RefreshStatus()
        {
            if (_sessionService.IsLoggedIn)
            {
                txtStatus.Text = $"当前用户: {Config.Cfg.UserName} ({Config.Cfg.UserCode})";
            }
            else
            {
                txtStatus.Text = "未登录";
            }
        }
    }
}
