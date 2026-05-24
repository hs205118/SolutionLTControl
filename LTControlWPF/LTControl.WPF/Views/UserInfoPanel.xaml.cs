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
        private readonly DeviceRegistryService _deviceRegistryService = new DeviceRegistryService();

        public UserInfoPanel()
        {
            InitializeComponent();
            txtServerUrl.Text = Config.Cfg.ServerUrl;
            txtUserCode.Text = Config.Cfg.UserCode;
            txtManualDeviceName.Text = $"WPF-{DateTime.Now:yyyyMMdd}";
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
                RefreshStatus();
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

        private void btnPopupLogin_Click(object sender, RoutedEventArgs e)
        {
            var login = new LoginWindow
            {
                Owner = MainWindow.Instance
            };
            login.ShowDialog();
            txtServerUrl.Text = Config.Cfg.ServerUrl;
            txtUserCode.Text = Config.Cfg.UserCode;
            RefreshStatus();
        }

        private async void btnRegister_Click(object sender, RoutedEventArgs e)
        {
            try
            {
                var serverUrl = txtServerUrl.Text.Trim();
                var userCode = txtRegUserCode.Text.Trim();
                var userName = txtRegUserName.Text.Trim();
                var email = txtRegEmail.Text.Trim();
                var pwd = txtRegPassword.Password;

                if (string.IsNullOrWhiteSpace(serverUrl))
                {
                    txtStatus.Text = "请先配置服务器地址。";
                    return;
                }
                if (string.IsNullOrWhiteSpace(userCode) || string.IsNullOrWhiteSpace(pwd))
                {
                    txtStatus.Text = "请输入账号和密码。";
                    return;
                }
                if (string.IsNullOrWhiteSpace(userName))
                {
                    userName = userCode;
                }

                txtStatus.Text = "正在注册...";
                var result = await _authService.RegisterAsync(serverUrl, userCode, userName, email, pwd);
                if (result.Success)
                {
                    txtStatus.Text = "注册成功，请切换到登录页面进行登录。";
                    txtUserCode.Text = userCode;
                    tabAuth.SelectedIndex = 0;
                }
                else
                {
                    txtStatus.Text = $"注册失败: {result.Message}";
                }
            }
            catch (Exception ex)
            {
                txtStatus.Text = $"注册异常: {ex.Message}";
            }
        }

        private async void btnCreateManualDevice_Click(object sender, RoutedEventArgs e)
        {
            if (!_sessionService.IsLoggedIn)
            {
                txtStatus.Text = "请先登录后再创建设备。";
                return;
            }
            var serverUrl = txtServerUrl.Text.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl))
            {
                serverUrl = Config.Cfg.ServerUrl;
            }
            var name = txtManualDeviceName.Text.Trim();
            if (string.IsNullOrWhiteSpace(name))
            {
                name = $"WPF-{DateTime.Now:yyyyMMddHHmmss}";
            }
            var result = await _deviceRegistryService.CreateManualDeviceAsync(serverUrl, Config.Cfg.UserToken, name, "Created by WPF");
            txtStatus.Text = result == "ok" ? $"手动设备创建成功: {name}" : $"手动设备创建失败: {result}";
        }

        private async void btnBindRelay_Click(object sender, RoutedEventArgs e)
        {
            if (!_sessionService.IsLoggedIn)
            {
                txtStatus.Text = "请先登录后再绑定中转设备。";
                return;
            }
            var hardwareId = txtRelayHardwareId.Text.Trim();
            if (string.IsNullOrWhiteSpace(hardwareId))
            {
                txtStatus.Text = "请输入中转硬件ID。";
                return;
            }
            var serverUrl = txtServerUrl.Text.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl))
            {
                serverUrl = Config.Cfg.ServerUrl;
            }
            var result = await _deviceRegistryService.BindRelayAsync(serverUrl, Config.Cfg.UserToken, hardwareId.Trim(), "RelayFromWPF");
            txtStatus.Text = result == "ok" ? $"中转设备绑定成功: {hardwareId}" : $"中转设备绑定失败: {result}";
        }

        private void btnOpenDashboard_Click(object sender, RoutedEventArgs e)
        {
            var baseUrl = txtServerUrl.Text.Trim();
            if (string.IsNullOrWhiteSpace(baseUrl))
            {
                baseUrl = Config.Cfg.ServerUrl;
            }

            Config.Cfg.ServerUrl = baseUrl;
            Config.ConfigAll();

            var token = Config.Cfg.UserToken;
            var dashboardUrl = $"{baseUrl.TrimEnd('/')}/api/dashboard/devices";
            if (!string.IsNullOrWhiteSpace(token))
            {
                dashboardUrl += $"?token={Uri.EscapeDataString(token)}";
            }

            var win = new DashboardWebViewWindow(dashboardUrl)
            {
                Owner = MainWindow.Instance
            };
            win.Show();
            txtStatus.Text = "已打开数据看板";
        }

        private void RefreshStatus()
        {
            if (_sessionService.IsLoggedIn)
            {
                pnlLoggedIn.Visibility = Visibility.Visible;
                txtNotLoggedIn.Visibility = Visibility.Collapsed;
                txtUserNameDisplay.Text = Config.Cfg.UserName;
                txtUserCodeDisplay.Text = Config.Cfg.UserCode;
                var initials = string.IsNullOrWhiteSpace(Config.Cfg.UserName) ? "U" : Config.Cfg.UserName[..1].ToUpper();
                txtAvatar.Text = initials;
                txtStatus.Text = $"当前用户: {Config.Cfg.UserName} ({Config.Cfg.UserCode})";
            }
            else
            {
                pnlLoggedIn.Visibility = Visibility.Collapsed;
                txtNotLoggedIn.Visibility = Visibility.Visible;
                txtStatus.Text = "未登录";
            }
        }
    }
}
