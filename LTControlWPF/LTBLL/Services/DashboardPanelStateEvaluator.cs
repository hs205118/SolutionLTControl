// 修改时间：2026-06-01  修改原因：抽取 DashboardPanel 的遮罩/导航状态决策，便于桌面侧自动化回归测试
using System;

namespace LTBLL.Services;

public enum DashboardPanelSurfaceState
{
    LoginRequired,
    SessionExpired,
    WebView,
}

public sealed class DashboardPanelRefreshResult
{
    public DashboardPanelSurfaceState SurfaceState { get; init; }
    public Uri? TargetUri { get; init; }
    public bool ShouldNavigate { get; init; }
}

public static class DashboardPanelStateEvaluator
{
    public static DashboardPanelRefreshResult Evaluate(
        string? serverUrl,
        string? token,
        bool tokenValid,
        DashboardWebSection section,
        Uri? currentSource)
    {
        var sessionState = DashboardWebViewPolicy.ResolveSessionState(serverUrl, token, tokenValid);
        if (sessionState == DashboardSessionState.MissingSession)
        {
            return new DashboardPanelRefreshResult
            {
                SurfaceState = DashboardPanelSurfaceState.LoginRequired,
            };
        }

        if (sessionState == DashboardSessionState.Expired)
        {
            return new DashboardPanelRefreshResult
            {
                SurfaceState = DashboardPanelSurfaceState.SessionExpired,
            };
        }

        var targetUri = DashboardWebViewPolicy.BuildSectionUri(serverUrl!, token!, section);
        return new DashboardPanelRefreshResult
        {
            SurfaceState = DashboardPanelSurfaceState.WebView,
            TargetUri = targetUri,
            ShouldNavigate = !DashboardWebViewPolicy.IsCurrentSourceMatchingSection(serverUrl!, token!, section, currentSource),
        };
    }
}