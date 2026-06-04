// 修改时间：2026-06-01  修改原因：抽取 Dashboard WebView 导航与登录态策略，供 WPF 看板和自动化测试复用
using System;

namespace LTBLL.Services;

public enum DashboardSessionState
{
    MissingSession,
    Ready,
    Expired,
}

public enum DashboardWebSection
{
    LiveBoard,
    Overview,
    Devices,
    UserCenter,
    DeviceBindings,
    ShareInvitations,
}

public static class DashboardWebViewPolicy
{
    public static DashboardSessionState ResolveSessionState(string? serverUrl, string? token, bool tokenValid)
    {
        if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
        {
            return DashboardSessionState.MissingSession;
        }

        return tokenValid ? DashboardSessionState.Ready : DashboardSessionState.Expired;
    }

    public static Uri BuildSectionUri(string serverUrl, string token, DashboardWebSection section)
    {
        var baseUrl = serverUrl.TrimEnd('/');
        var encodedToken = Uri.EscapeDataString(token);
        return section switch
        {
            DashboardWebSection.LiveBoard => new Uri($"{baseUrl}/api/dashboard/wpf?token={encodedToken}", UriKind.Absolute),
            DashboardWebSection.Overview => new Uri($"{baseUrl}/api/dashboard/overview", UriKind.Absolute),
            DashboardWebSection.Devices => new Uri($"{baseUrl}/api/dashboard/devices", UriKind.Absolute),
            DashboardWebSection.UserCenter => new Uri($"{baseUrl}/api/dashboard/user-center?token={encodedToken}", UriKind.Absolute),
            DashboardWebSection.DeviceBindings => new Uri($"{baseUrl}/api/dashboard/wpf-device-bindings?token={encodedToken}", UriKind.Absolute),
            DashboardWebSection.ShareInvitations => new Uri($"{baseUrl}/api/dashboard/wpf-share-invitations?token={encodedToken}", UriKind.Absolute),
            _ => new Uri($"{baseUrl}/api/dashboard/wpf?token={encodedToken}", UriKind.Absolute),
        };
    }

    public static bool IsAllowedNavigation(string serverUrl, string? targetUrl)
    {
        if (string.IsNullOrWhiteSpace(targetUrl))
        {
            return false;
        }

        if (string.Equals(targetUrl, "about:blank", StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        if (!Uri.TryCreate(serverUrl, UriKind.Absolute, out var serverUri))
        {
            return false;
        }

        if (!Uri.TryCreate(targetUrl, UriKind.Absolute, out var targetUri))
        {
            return false;
        }

        var sameServer = Uri.Compare(
            serverUri,
            targetUri,
            UriComponents.SchemeAndServer,
            UriFormat.Unescaped,
            StringComparison.OrdinalIgnoreCase) == 0;

        if (!sameServer)
        {
            return false;
        }

        var path = targetUri.AbsolutePath;
        return path.StartsWith("/api/dashboard", StringComparison.OrdinalIgnoreCase)
             || path.Equals("/monitor_board", StringComparison.OrdinalIgnoreCase)
             || path.StartsWith("/device/", StringComparison.OrdinalIgnoreCase)
             || path.Equals("/device_bindings", StringComparison.OrdinalIgnoreCase)
             || path.Equals("/share_invitations", StringComparison.OrdinalIgnoreCase)
             || path.StartsWith("/membership/", StringComparison.OrdinalIgnoreCase)
             || path.StartsWith("/api/admin/", StringComparison.OrdinalIgnoreCase)
             || path.Equals("/admin/login", StringComparison.OrdinalIgnoreCase)
             || path.StartsWith("/admin/", StringComparison.OrdinalIgnoreCase)
             || path.StartsWith("/admin/membership", StringComparison.OrdinalIgnoreCase);
    }

    public static bool IsCurrentSourceMatchingSection(string serverUrl, string token, DashboardWebSection section, Uri? currentSource)
    {
        if (currentSource is null)
        {
            return false;
        }

        if (!Uri.TryCreate(serverUrl, UriKind.Absolute, out var serverUri))
        {
            return false;
        }

        var sameServer = Uri.Compare(
            serverUri,
            currentSource,
            UriComponents.SchemeAndServer,
            UriFormat.Unescaped,
            StringComparison.OrdinalIgnoreCase) == 0;
        if (!sameServer)
        {
            return false;
        }

        var path = currentSource.AbsolutePath;
        return section switch
        {
            DashboardWebSection.LiveBoard => path.Equals("/api/dashboard/wpf", StringComparison.OrdinalIgnoreCase)
                                             || path.Equals("/monitor_board", StringComparison.OrdinalIgnoreCase)
                                             || path.StartsWith("/device/", StringComparison.OrdinalIgnoreCase),
            DashboardWebSection.Overview => path.Equals("/api/dashboard/overview", StringComparison.OrdinalIgnoreCase),
            DashboardWebSection.Devices => path.Equals("/api/dashboard/devices", StringComparison.OrdinalIgnoreCase)
                                           || path.StartsWith("/api/dashboard/device/", StringComparison.OrdinalIgnoreCase),
            DashboardWebSection.UserCenter => path.Equals("/api/dashboard/user-center", StringComparison.OrdinalIgnoreCase)
                                              || path.Equals("/membership/user-center", StringComparison.OrdinalIgnoreCase)
                                              || path.StartsWith("/admin/membership", StringComparison.OrdinalIgnoreCase)
                                              || path.Equals("/admin/login", StringComparison.OrdinalIgnoreCase),
            DashboardWebSection.DeviceBindings => path.Equals("/api/dashboard/wpf-device-bindings", StringComparison.OrdinalIgnoreCase)
                                                  || path.Equals("/device_bindings", StringComparison.OrdinalIgnoreCase)
                                                  || path.StartsWith("/device/", StringComparison.OrdinalIgnoreCase),
            DashboardWebSection.ShareInvitations => path.Equals("/api/dashboard/wpf-share-invitations", StringComparison.OrdinalIgnoreCase)
                                                    || path.Equals("/share_invitations", StringComparison.OrdinalIgnoreCase),
            _ => false,
        };
    }
}
