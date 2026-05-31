using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

namespace LTControl.Views;

public partial class UserInfoPanel : UserControl
{
    private readonly SessionService _sessionService = new SessionService();
    private readonly MembershipService _membershipService = new MembershipService();
    private readonly BillingService _billingService = new BillingService();
    private readonly DeviceRegistryService _deviceRegistryService = new DeviceRegistryService();

    public UserInfoPanel()
    {
        InitializeComponent();
    }

    private void UserInfoPanel_Loaded(object sender, RoutedEventArgs e)
    {
        SessionService.LoginStateChanged += OnLoginStateChanged;
        RefreshStatus();
        _ = LoadServerDataAsync();
    }

    private void UserInfoPanel_Unloaded(object sender, RoutedEventArgs e)
    {
        SessionService.LoginStateChanged -= OnLoginStateChanged;
    }

    private void OnLoginStateChanged(object? sender, EventArgs e)
    {
        Dispatcher.BeginInvoke(() =>
        {
            RefreshStatus();
            _ = LoadServerDataAsync();
        });
    }

    private void RefreshStatus()
    {
        var loggedIn = _sessionService.IsLoggedIn;
        btnLogout.IsEnabled = loggedIn;
        btnRefresh.IsEnabled = loggedIn;
        txtActivationCode.IsEnabled = loggedIn;
        cbPlans.IsEnabled = loggedIn;

        if (loggedIn)
        {
            var name = Config.Cfg.UserName ?? string.Empty;
            var code = Config.Cfg.UserCode ?? string.Empty;
            txtUserNameDisplay.Text = string.IsNullOrWhiteSpace(name) ? code : name;
            txtUserCodeDisplay.Text = $"账号：{code}";
            txtAvatar.Text = (name.Length > 0 ? name[0] : (code.Length > 0 ? code[0] : 'U')).ToString().ToUpper();
        }
        else
        {
            txtUserNameDisplay.Text = "尚未登录";
            txtUserCodeDisplay.Text = "请登录服务器账号";
            txtAvatar.Text = "U";
            txtMembershipStatus.Text = "会员状态：--";
            txtExpireAt.Text = "到期时间：--";
            txtOrderInfo.Text = string.Empty;
            lstDevices.ItemsSource = null;
            lstRecords.ItemsSource = null;
            cbPlans.ItemsSource = null;
        }
    }

    private async Task LoadServerDataAsync()
    {
        if (!_sessionService.IsLoggedIn)
        {
            return;
        }

        var server = Config.Cfg.ServerUrl.Trim();
        var token = Config.Cfg.UserToken.Trim();
        try
        {
            var status = await _membershipService.GetStatusAsync(server, token);
            txtMembershipStatus.Text = status.IsActive ? "会员状态：有效" : status.EverActivated ? "会员状态：已过期" : "会员状态：未激活";
            txtExpireAt.Text = string.IsNullOrWhiteSpace(status.ExpireAt) ? "到期时间：--" : $"到期时间：{status.ExpireAt}";

            cbPlans.ItemsSource = await _membershipService.GetPlansAsync(server, token);
            lstDevices.ItemsSource = await _deviceRegistryService.GetMyDevicesAsync(server, token);
            lstRecords.ItemsSource = await _membershipService.GetRecordsAsync(server, token);
        }
        catch (Exception ex)
        {
            txtMembershipStatus.Text = "会员状态：读取失败";
            txtOrderInfo.Text = ex.Message;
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
        _ = LoadServerDataAsync();
    }

    private void btnRefresh_Click(object sender, RoutedEventArgs e)
    {
        _ = LoadServerDataAsync();
    }

    private async void btnActivate_Click(object sender, RoutedEventArgs e)
    {
        if (!_sessionService.IsLoggedIn)
        {
            Message.Show("请先登录账号");
            return;
        }
        var code = txtActivationCode.Text.Trim();
        if (string.IsNullOrWhiteSpace(code))
        {
            Message.Show("请输入激活卡密");
            return;
        }

        try
        {
            var result = await _membershipService.ActivateCardAsync(Config.Cfg.ServerUrl, Config.Cfg.UserToken, code);
            if (!result.Success)
            {
                Message.Show($"激活失败：{result.Message}");
                return;
            }
            txtActivationCode.Text = string.Empty;
            Message.Show("激活成功");
            await LoadServerDataAsync();
        }
        catch (Exception ex)
        {
            Message.Show($"激活异常：{ex.Message}");
        }
    }

    private void btnCreateWechat_Click(object sender, RoutedEventArgs e)
    {
        _ = CreateOrderAsync("wechat");
    }

    private void btnCreateAlipay_Click(object sender, RoutedEventArgs e)
    {
        _ = CreateOrderAsync("alipay");
    }

    private async Task CreateOrderAsync(string channel)
    {
        if (!_sessionService.IsLoggedIn)
        {
            Message.Show("请先登录账号");
            return;
        }
        if (cbPlans.SelectedItem is not MembershipPlanItem plan)
        {
            Message.Show("请选择会员套餐");
            return;
        }

        try
        {
            var order = await _billingService.CreateOrderAsync(Config.Cfg.ServerUrl, Config.Cfg.UserToken, channel, plan.Id);
            if (!order.Success)
            {
                Message.Show($"下单失败：{order.Message}");
                return;
            }
            txtOrderInfo.Text = $"订单号：{order.OrderNo}\r\n金额：¥{order.AmountCent / 100.0:0.00}\r\n状态：{order.Status}\r\n支付数据：\r\n{order.PayData}";
        }
        catch (Exception ex)
        {
            Message.Show($"下单异常：{ex.Message}");
        }
    }
}
