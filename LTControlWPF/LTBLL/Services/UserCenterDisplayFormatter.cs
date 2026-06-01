// 修改时间：2026-06-01  修改原因：统一 WPF 用户中心的会员状态与设备权限展示文案，减少与网站端的语义偏差
using System;
using System.Collections.Generic;

namespace LTBLL.Services;

public static class UserCenterDisplayFormatter
{
    public static string FormatMembershipStatusText(MembershipStatusResult status)
    {
        return $"会员状态：{FormatMembershipState(status)}";
    }

    public static string FormatMembershipState(MembershipStatusResult status)
    {
        if (status.IsActive)
        {
            return "有效";
        }

        return status.EverActivated ? "已过期" : "未激活";
    }

    public static string FormatMembershipExpireAtText(MembershipStatusResult status)
    {
        if (string.IsNullOrWhiteSpace(status.ExpireAt))
        {
            return "到期时间：--";
        }

        return DateTimeOffset.TryParse(status.ExpireAt, out var expireAt)
            ? $"到期时间：{expireAt.LocalDateTime:yyyy-MM-dd HH:mm}"
            : $"到期时间：{status.ExpireAt}";
    }

    public static string FormatDeviceOwnershipLabel(DeviceRegistryItem item)
    {
        return item.IsOwner ? "我创建" : "共享给我";
    }

    public static string FormatDevicePermissionSummary(DeviceRegistryItem item)
    {
        var permissions = new List<string>();
        if (item.CanView)
        {
            permissions.Add("查看");
        }
        if (item.CanMeasure)
        {
            permissions.Add("测量");
        }
        if (item.CanDownload)
        {
            permissions.Add("下载");
        }
        if (item.CanDelete)
        {
            permissions.Add("删除");
        }
        return permissions.Count == 0 ? "无" : string.Join('、', permissions);
    }

    public static string FormatDevicePermissionSummary(DevicePermissionItem item)
    {
        var permissions = new List<string>();
        if (item.CanView)
        {
            permissions.Add("查看");
        }
        if (item.CanMeasure)
        {
            permissions.Add("测量");
        }
        if (item.CanDownload)
        {
            permissions.Add("下载");
        }
        if (item.CanDelete)
        {
            permissions.Add("删除");
        }
        return permissions.Count == 0 ? "无" : string.Join('、', permissions);
    }

    public static string FormatDeviceAccessSummary(DeviceRegistryItem item)
    {
        return $"归属：{FormatDeviceOwnershipLabel(item)} | 权限：{FormatDevicePermissionSummary(item)}";
    }

    public static string FormatDeviceMetaSummary(DeviceRegistryItem item)
    {
        var sourceLabel = item.SourceType switch
        {
            "manual" => "手动创建设备",
            "relay" => "中转设备",
            _ => string.IsNullOrWhiteSpace(item.SourceType) ? "未知来源" : item.SourceType,
        };
        var lastDataText = FormatOptionalDate(item.LastDataTime);
        return $"来源：{sourceLabel} | 最近数据：{lastDataText} | 数据包：{item.TotalPackets}";
    }

    public static string FormatDevicePermissionIdentity(DevicePermissionItem item)
    {
        var roleLabel = item.IsOwner ? "主用户" : "共享用户";
        var account = string.IsNullOrWhiteSpace(item.LoginName) ? item.Email : item.LoginName;
        return $"{roleLabel}：{account}";
    }

    public static string FormatShareInvitationStatus(string status)
    {
        return status switch
        {
            "pending" => "待处理",
            "accepted" => "已接受",
            "rejected" => "已拒绝",
            _ => string.IsNullOrWhiteSpace(status) ? "未知" : status,
        };
    }

    public static string FormatShareInvitationSource(DeviceShareInvitationItem item)
    {
        var sender = string.IsNullOrWhiteSpace(item.FromRealName)
            ? item.FromLoginName
            : $"{item.FromRealName} ({item.FromLoginName})";
        var time = string.IsNullOrWhiteSpace(item.Time) ? "--" : item.Time;
        return $"分享人：{sender} | 状态：{FormatShareInvitationStatus(item.Status)} | 时间：{time}";
    }

    public static string FormatDeviceShareRelationSummary(DeviceShareRelationGroup group)
    {
        return $"已共享 {group.SharedUsers.Count} 人 | 待处理邀请 {group.PendingInvitations.Count} 条";
    }

    private static string FormatOptionalDate(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return "--";
        }

        return DateTimeOffset.TryParse(value, out var dt)
            ? dt.LocalDateTime.ToString("yyyy-MM-dd HH:mm")
            : value;
    }
}