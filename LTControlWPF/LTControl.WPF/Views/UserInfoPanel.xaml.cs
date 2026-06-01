using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Collections.Generic;
using System.Linq;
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
    private readonly TimeSpan _shareInvitationRefreshThrottle = TimeSpan.FromSeconds(3);
    private DateTime _lastShareInvitationRefreshAt = DateTime.MinValue;
    private bool _isRefreshingShareInvitations = false;
    private List<DeviceShareInvitationItem> _shareInvitationsCache = new();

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
            lstShareInvitations.ItemsSource = null;
            lstShareRelations.ItemsSource = null;
            lstRecords.ItemsSource = null;
            cbPlans.ItemsSource = null;
            _shareInvitationsCache = new List<DeviceShareInvitationItem>();
        }
    }

    private async Task LoadServerDataAsync()
    {
        if (!_sessionService.IsLoggedIn)
        {
            return;
        }

        // 修改时间：2026-06-01  修改原因：token 过期时自动静默续签，避免用户未退出却频繁被要求重新登录
        var sessionReady = await _sessionService.EnsureSessionAvailableAsync(validateToken: true);
        if (!sessionReady)
        {
            txtMembershipStatus.Text = "会员状态：请重新登录";
            txtOrderInfo.Text = "登录态已失效且无法自动续签，请手动登录一次。";
            return;
        }

        var server = Config.Cfg.ServerUrl.Trim();
        var token = Config.Cfg.UserToken.Trim();
        try
        {
            var status = await _membershipService.GetStatusAsync(server, token);
            // 修改时间：2026-06-01  修改原因：会员状态与到期时间改为通过统一 formatter 生成，避免桌面端和网站端语义漂移
            txtMembershipStatus.Text = UserCenterDisplayFormatter.FormatMembershipStatusText(status);
            txtExpireAt.Text = UserCenterDisplayFormatter.FormatMembershipExpireAtText(status);

            cbPlans.ItemsSource = await _membershipService.GetPlansAsync(server, token);
            lstDevices.ItemsSource = await _deviceRegistryService.GetMyDevicesAsync(server, token);
            await LoadShareInvitationsAsync(force: true, showThrottleMessage: false);
            lstShareRelations.ItemsSource = await _deviceRegistryService.GetOwnedDeviceShareRelationsAsync(server, token);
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

    // 修改时间：2026-06-01  修改原因：共享邀请列表支持状态筛选，减少用户频繁切页时的信息噪声
    private void cbShareInviteStatusFilter_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        ApplyShareInvitationFilter();
    }

    // 修改时间：2026-06-01  修改原因：共享邀请刷新入口增加节流，降低短时间重复请求压力
    private async void btnRefreshShareInvitations_Click(object sender, RoutedEventArgs e)
    {
        await LoadShareInvitationsAsync(force: false, showThrottleMessage: true);
    }

    // 修改时间：2026-06-01  修改原因：在“当前共享关系”里支持一键解除共享用户访问权限
    private async void btnRevokeSharedUser_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not FrameworkElement { Tag: DevicePermissionItem item })
        {
            return;
        }

        var result = await _deviceRegistryService.RevokeSharedUserAsync(
            Config.Cfg.ServerUrl,
            Config.Cfg.UserToken,
            item.BusinessDeviceId,
            item.UserId);
        Message.Show(result.Success ? "已解除共享用户" : $"解除失败：{result.Message}");
        if (result.Success)
        {
            lstShareRelations.ItemsSource = await _deviceRegistryService.GetOwnedDeviceShareRelationsAsync(Config.Cfg.ServerUrl, Config.Cfg.UserToken);
        }
    }

    // 修改时间：2026-06-01  修改原因：在“当前共享关系”里支持一键撤回待处理邀请
    private async void btnCancelPendingInvite_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not FrameworkElement { Tag: DeviceShareInvitationItem item })
        {
            return;
        }

        var result = await _deviceRegistryService.CancelPendingInvitationAsync(
            Config.Cfg.ServerUrl,
            Config.Cfg.UserToken,
            item.BusinessDeviceId,
            item.InviteId);
        Message.Show(result.Success ? "已撤回邀请" : $"撤回失败：{result.Message}");
        if (result.Success)
        {
            lstShareRelations.ItemsSource = await _deviceRegistryService.GetOwnedDeviceShareRelationsAsync(Config.Cfg.ServerUrl, Config.Cfg.UserToken);
            await LoadShareInvitationsAsync(force: true, showThrottleMessage: false);
        }
    }

    // 修改时间：2026-06-01  修改原因：支持在 WPF 直接接受分享邀请，避免必须进入网站共享邀请页
    private async void btnAcceptShareInvite_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not FrameworkElement { Tag: DeviceShareInvitationItem item })
        {
            return;
        }

        var result = await _deviceRegistryService.AcceptShareInvitationAsync(Config.Cfg.ServerUrl, Config.Cfg.UserToken, item.InviteId);
        Message.Show(result.Success ? "已接受分享邀请" : $"处理失败：{result.Message}");
        if (result.Success)
        {
            await LoadServerDataAsync();
        }
    }

    // 修改时间：2026-06-01  修改原因：支持在 WPF 直接拒绝分享邀请，和网站端行为保持一致
    private async void btnRejectShareInvite_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not FrameworkElement { Tag: DeviceShareInvitationItem item })
        {
            return;
        }

        var result = await _deviceRegistryService.RejectShareInvitationAsync(Config.Cfg.ServerUrl, Config.Cfg.UserToken, item.InviteId);
        Message.Show(result.Success ? "已拒绝分享邀请" : $"处理失败：{result.Message}");
        if (result.Success)
        {
            await LoadServerDataAsync();
        }
    }

    private async Task LoadShareInvitationsAsync(bool force, bool showThrottleMessage)
    {
        if (!_sessionService.IsLoggedIn)
        {
            lstShareInvitations.ItemsSource = null;
            _shareInvitationsCache = new List<DeviceShareInvitationItem>();
            return;
        }

        if (_isRefreshingShareInvitations)
        {
            return;
        }

        var now = DateTime.UtcNow;
        if (!force && !ShareInvitationListHelper.CanRefresh(now, _lastShareInvitationRefreshAt, _shareInvitationRefreshThrottle))
        {
            if (showThrottleMessage)
            {
                Message.Show("刷新过于频繁，请稍后再试");
            }
            return;
        }

        _isRefreshingShareInvitations = true;
        try
        {
            var server = Config.Cfg.ServerUrl.Trim();
            var token = Config.Cfg.UserToken.Trim();
            _shareInvitationsCache = await _deviceRegistryService.GetShareInvitationsAsync(server, token);
            _lastShareInvitationRefreshAt = DateTime.UtcNow;
            ApplyShareInvitationFilter();
        }
        finally
        {
            _isRefreshingShareInvitations = false;
        }
    }

    private void ApplyShareInvitationFilter()
    {
        // 修改时间：2026-06-01  修改原因：修复筛选控件初始化时序导致的空引用崩溃
        if (cbShareInviteStatusFilter is null || lstShareInvitations is null)
        {
            return;
        }

        var selected = cbShareInviteStatusFilter.SelectedItem as ComboBoxItem;
        var status = selected?.Tag as string;
        var result = ShareInvitationListHelper.FilterByStatus(_shareInvitationsCache, status);
        lstShareInvitations.ItemsSource = result;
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
