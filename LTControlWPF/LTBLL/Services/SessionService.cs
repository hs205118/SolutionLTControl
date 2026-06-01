using LTBLL.Utils;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace LTBLL.Services
{
    public class SessionService
    {
        // 修改时间：2026-05-28  修改原因：登录/登出时通知 Dashboard 等组件刷新服务器数据
        public static event EventHandler? LoginStateChanged;

        private static readonly SemaphoreSlim _sessionLock = new(1, 1);
        private static readonly byte[] _entropy = Encoding.UTF8.GetBytes("LTControl.WPF.Session.v1");
        private readonly IAuthService _authService;

        public SessionService(IAuthService? authService = null)
        {
            _authService = authService ?? new AuthService();
        }

        public bool IsLoggedIn => !string.IsNullOrWhiteSpace(Config.Cfg.UserToken);

        public void SaveLogin(string token, string userCode, string userName, string? serverUrl = null, string? plainPassword = null)
        {
            Config.Cfg.UserToken = token ?? string.Empty;
            Config.Cfg.UserCode = userCode ?? string.Empty;
            Config.Cfg.UserName = userName ?? string.Empty;
            if (!string.IsNullOrWhiteSpace(serverUrl))
            {
                Config.Cfg.ServerUrl = serverUrl.Trim();
            }
            if (!string.IsNullOrWhiteSpace(userCode))
            {
                Config.Cfg.SavedUserCode = userCode.Trim();
            }
            if (!string.IsNullOrWhiteSpace(plainPassword))
            {
                Config.Cfg.SavedUserPasswordCipher = ProtectPassword(plainPassword.Trim());
            }
            Config.ConfigAll();
            LoginStateChanged?.Invoke(null, EventArgs.Empty);
        }

        // 修改时间：2026-06-01  修改原因：统一会话可用性判断，token 失效后尝试静默续签以避免重复手工登录
        public async Task<bool> EnsureSessionAvailableAsync(bool validateToken)
        {
            await _sessionLock.WaitAsync();
            try
            {
                var server = Config.Cfg.ServerUrl?.Trim() ?? string.Empty;
                var token = Config.Cfg.UserToken?.Trim() ?? string.Empty;
                if (string.IsNullOrWhiteSpace(server))
                {
                    return false;
                }

                if (!string.IsNullOrWhiteSpace(token) && !validateToken)
                {
                    return true;
                }

                if (!string.IsNullOrWhiteSpace(token))
                {
                    var isValid = await _authService.ValidateTokenAsync(server, token);
                    if (isValid)
                    {
                        return true;
                    }
                }

                return await TrySilentReloginAsync(server);
            }
            finally
            {
                _sessionLock.Release();
            }
        }

        public void Logout()
        {
            Config.Cfg.UserToken = string.Empty;
            Config.Cfg.UserCode = string.Empty;
            Config.Cfg.UserName = string.Empty;
            Config.Cfg.SavedUserCode = string.Empty;
            Config.Cfg.SavedUserPasswordCipher = string.Empty;
            Config.ConfigAll();
            LoginStateChanged?.Invoke(null, EventArgs.Empty);
        }

        private async Task<bool> TrySilentReloginAsync(string server)
        {
            var savedUserCode = Config.Cfg.SavedUserCode?.Trim() ?? string.Empty;
            var cipher = Config.Cfg.SavedUserPasswordCipher?.Trim() ?? string.Empty;
            if (string.IsNullOrWhiteSpace(savedUserCode) || string.IsNullOrWhiteSpace(cipher))
            {
                return false;
            }

            var password = UnprotectPassword(cipher);
            if (string.IsNullOrWhiteSpace(password))
            {
                return false;
            }

            var login = await _authService.LoginAsync(server, savedUserCode, password);
            if (!login.Success || string.IsNullOrWhiteSpace(login.Token))
            {
                return false;
            }

            SaveLogin(login.Token, login.UserCode, login.UserName, server);
            return true;
        }

        private static string ProtectPassword(string plain)
        {
            var input = Encoding.UTF8.GetBytes(plain);
            var encrypted = ProtectedData.Protect(input, _entropy, DataProtectionScope.CurrentUser);
            return Convert.ToBase64String(encrypted);
        }

        private static string UnprotectPassword(string cipher)
        {
            try
            {
                var data = Convert.FromBase64String(cipher);
                var decrypted = ProtectedData.Unprotect(data, _entropy, DataProtectionScope.CurrentUser);
                return Encoding.UTF8.GetString(decrypted);
            }
            catch
            {
                return string.Empty;
            }
        }
    }
}
