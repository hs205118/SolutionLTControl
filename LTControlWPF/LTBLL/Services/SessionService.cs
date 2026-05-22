using LTBLL.Utils;

namespace LTBLL.Services
{
    public class SessionService
    {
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
        }

        public void Logout()
        {
            Config.Cfg.UserToken = string.Empty;
            Config.Cfg.UserCode = string.Empty;
            Config.Cfg.UserName = string.Empty;
            Config.ConfigAll();
        }
    }
}
