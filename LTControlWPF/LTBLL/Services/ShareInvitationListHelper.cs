using System;
using System.Collections.Generic;
using System.Linq;

namespace LTBLL.Services;

// 修改时间：2026-06-01  修改原因：抽取共享邀请筛选与刷新节流纯逻辑，便于自动化测试与避免 UI 线程空引用崩溃
public static class ShareInvitationListHelper
{
    public static bool CanRefresh(DateTime nowUtc, DateTime lastRefreshUtc, TimeSpan throttle)
    {
        return nowUtc - lastRefreshUtc >= throttle;
    }

    public static List<DeviceShareInvitationItem> FilterByStatus(
        IEnumerable<DeviceShareInvitationItem>? source,
        string? status)
    {
        var items = source ?? Enumerable.Empty<DeviceShareInvitationItem>();
        var normalized = (status ?? "all").Trim().ToLowerInvariant();
        if (string.Equals(normalized, "all", StringComparison.OrdinalIgnoreCase))
        {
            return items.Where(static item => item is not null).ToList();
        }

        return items
            .Where(static item => item is not null)
            .Where(item => string.Equals(item.Status ?? string.Empty, normalized, StringComparison.OrdinalIgnoreCase))
            .ToList();
    }
}