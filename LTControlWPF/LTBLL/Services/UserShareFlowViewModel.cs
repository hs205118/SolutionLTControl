using System;
using System.Collections.Generic;
using System.Threading.Tasks;

namespace LTBLL.Services;

// 修改时间：2026-06-01  修改原因：新增共享流程 ViewModel，支持“按钮动作后列表刷新”自动化验证
public class UserShareFlowViewModel
{
    private readonly IDeviceRegistryShareService _shareService;
    private readonly TimeSpan _refreshThrottle;
    private DateTime _lastInvitationRefreshAt = DateTime.MinValue;

    public UserShareFlowViewModel(IDeviceRegistryShareService shareService, TimeSpan? refreshThrottle = null)
    {
        _shareService = shareService;
        _refreshThrottle = refreshThrottle ?? TimeSpan.FromSeconds(3);
    }

    public string SelectedInvitationStatus { get; private set; } = "all";
    public List<DeviceShareInvitationItem> AllInvitations { get; private set; } = new();
    public List<DeviceShareInvitationItem> VisibleInvitations { get; private set; } = new();
    public List<DeviceShareRelationGroup> ShareRelations { get; private set; } = new();

    public async Task InitializeAsync(string serverUrl, string token)
    {
        await RefreshInvitationsAsync(serverUrl, token, force: true);
        await RefreshRelationsAsync(serverUrl, token);
    }

    public void SetInvitationStatusFilter(string? status)
    {
        SelectedInvitationStatus = string.IsNullOrWhiteSpace(status) ? "all" : status.Trim().ToLowerInvariant();
        VisibleInvitations = ShareInvitationListHelper.FilterByStatus(AllInvitations, SelectedInvitationStatus);
    }

    public async Task<(bool Success, string Message)> RefreshInvitationsAsync(string serverUrl, string token, bool force)
    {
        var now = DateTime.UtcNow;
        if (!force && !ShareInvitationListHelper.CanRefresh(now, _lastInvitationRefreshAt, _refreshThrottle))
        {
            return (false, "刷新过于频繁，请稍后再试");
        }

        AllInvitations = await _shareService.GetShareInvitationsAsync(serverUrl, token);
        _lastInvitationRefreshAt = now;
        VisibleInvitations = ShareInvitationListHelper.FilterByStatus(AllInvitations, SelectedInvitationStatus);
        return (true, string.Empty);
    }

    public async Task RefreshRelationsAsync(string serverUrl, string token)
    {
        ShareRelations = await _shareService.GetOwnedDeviceShareRelationsAsync(serverUrl, token);
    }

    public async Task<ServiceActionResult> AcceptInvitationAsync(string serverUrl, string token, int inviteId)
    {
        var result = await _shareService.AcceptShareInvitationAsync(serverUrl, token, inviteId);
        if (result.Success)
        {
            await RefreshInvitationsAsync(serverUrl, token, force: true);
            await RefreshRelationsAsync(serverUrl, token);
        }
        return result;
    }

    public async Task<ServiceActionResult> RejectInvitationAsync(string serverUrl, string token, int inviteId)
    {
        var result = await _shareService.RejectShareInvitationAsync(serverUrl, token, inviteId);
        if (result.Success)
        {
            await RefreshInvitationsAsync(serverUrl, token, force: true);
            await RefreshRelationsAsync(serverUrl, token);
        }
        return result;
    }

    public async Task<ServiceActionResult> RevokeSharedUserAsync(string serverUrl, string token, DevicePermissionItem item)
    {
        var result = await _shareService.RevokeSharedUserAsync(serverUrl, token, item.BusinessDeviceId, item.UserId);
        if (result.Success)
        {
            await RefreshRelationsAsync(serverUrl, token);
        }
        return result;
    }

    public async Task<ServiceActionResult> CancelPendingInvitationAsync(string serverUrl, string token, DeviceShareInvitationItem item)
    {
        var result = await _shareService.CancelPendingInvitationAsync(serverUrl, token, item.BusinessDeviceId, item.InviteId);
        if (result.Success)
        {
            await RefreshRelationsAsync(serverUrl, token);
            await RefreshInvitationsAsync(serverUrl, token, force: true);
        }
        return result;
    }
}