using System.Threading.Tasks;

namespace LTBLL.Services;

// 修改时间：2026-06-01  修改原因：抽象认证服务，支持会话自动续签逻辑的可测试实现
public interface IAuthService
{
    Task<AuthLoginResult> LoginAsync(string serverUrl, string userCode, string userPwd);

    Task<bool> ValidateTokenAsync(string serverUrl, string token);

    Task<AuthRegisterResult> RegisterAsync(string serverUrl, string userCode, string userName, string email, string userPwd);

    Task<AuthSimpleResult> SendForgotPasswordCodeAsync(string serverUrl, string email);

    Task<AuthSimpleResult> ResetPasswordAsync(string serverUrl, string email, string code, string newPassword);
}

public class AuthSimpleResult
{
    public bool Success { get; set; }
    public string Message { get; set; } = string.Empty;
}
