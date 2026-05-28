using LTBLL.Utils;

namespace LTBLL.Services
{
    public class SessionService
    {
        // 修改时间：2026-05-28  修改原因：登录/登出时通知 Dashboard 等组件刷新服务器数据
        public static event EventHandler? LoginStateChanged;

        public bool IsLoggedIn => !string.IsNullOrWhiteSpace(Config.Cfg.UserToken);

        public void SaveLogin(string token, string userCode, string userName, string? serverUrl = null)
        {
            Config.Cfg.UserToken = token ?? string.Empty;
            Config.Cfg.UserCode = userCode ?? string.Empty;
            Config.Cfg.UserName = userName ?? string.Empty;
            if (!string.IsNullOrWhiteSpace(serverUrl))
            {
                Config.Cfg.ServerUrl = serverUrl.Trim();
            }
            Config.ConfigAll();
            LoginStateChanged?.Invoke(null, EventArgs.Empty);
        }

        public void Logout()
        {
            Config.Cfg.UserToken = string.Empty;
            Config.Cfg.UserCode = string.Empty;
            Config.Cfg.UserName = string.Empty;
            Config.ConfigAll();
            LoginStateChanged?.Invoke(null, EventArgs.Empty);
        }
    }
}
