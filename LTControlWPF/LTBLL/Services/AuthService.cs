using Newtonsoft.Json;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;

namespace LTBLL.Services
{
    public class AuthService : IAuthService
    {
        private readonly HttpClient _httpClient = new HttpClient
        {
            Timeout = TimeSpan.FromSeconds(15)
        };

        public async Task<AuthLoginResult> LoginAsync(string serverUrl, string userCode, string userPwd)
        {
            var url = BuildUrl(serverUrl, "/api/auth/login");
            var payload = new
            {
                UserCode = userCode,
                UserPwd = userPwd
            };
            var body = new StringContent(JsonConvert.SerializeObject(payload), Encoding.UTF8, "application/json");
            var response = await _httpClient.PostAsync(url, body);
            var text = await HttpJsonHelper.ReadTextAsync(response);
            var data = HttpJsonHelper.DeserializeObject<AuthLoginResponse>(text, "Auth.Login")
                       ?? new AuthLoginResponse
                       {
                           Success = false,
                           Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)response.StatusCode}")
                       };

            return new AuthLoginResult
            {
                Success = response.IsSuccessStatusCode && data.Success,
                Message = data.Message ?? string.Empty,
                Token = data.Token ?? string.Empty,
                UserCode = data.UserCode ?? userCode,
                UserName = data.UserName ?? userCode
            };
        }

        public async Task<bool> ValidateTokenAsync(string serverUrl, string token)
        {
            if (string.IsNullOrWhiteSpace(token))
            {
                return false;
            }
            var req = new HttpRequestMessage(HttpMethod.Get, BuildUrl(serverUrl, "/api/auth/authToken"));
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            var response = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(response);
            var data = HttpJsonHelper.DeserializeObject<AuthTokenResponse>(text, "Auth.ValidateToken");
            return response.IsSuccessStatusCode && data?.Success == true;
        }

        public async Task<AuthRegisterResult> RegisterAsync(string serverUrl, string userCode, string userName, string email, string userPwd)
        {
            var url = BuildUrl(serverUrl, "/api/auth/register");
            var payload = new
            {
                UserCode = userCode,
                UserName = userName,
                Email = email,
                UserPwd = userPwd
            };
            var body = new StringContent(JsonConvert.SerializeObject(payload), Encoding.UTF8, "application/json");
            var response = await _httpClient.PostAsync(url, body);
            var text = await HttpJsonHelper.ReadTextAsync(response);
            var data = HttpJsonHelper.DeserializeObject<AuthRegisterResponse>(text, "Auth.Register")
                       ?? new AuthRegisterResponse
                       {
                           Success = false,
                           Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)response.StatusCode}")
                       };
            return new AuthRegisterResult
            {
                Success = response.IsSuccessStatusCode && data.Success,
                Message = data.Message ?? string.Empty
            };
        }

        public async Task<AuthSimpleResult> SendForgotPasswordCodeAsync(string serverUrl, string email)
        {
            var url = BuildUrl(serverUrl, "/api/auth/forgot_password/send_code");
            var payload = new { Email = email };
            var body = new StringContent(JsonConvert.SerializeObject(payload), Encoding.UTF8, "application/json");
            var response = await _httpClient.PostAsync(url, body);
            var text = await HttpJsonHelper.ReadTextAsync(response);
            var data = HttpJsonHelper.DeserializeObject<AuthSimpleResponse>(text, "Auth.SendForgotPasswordCode")
                       ?? new AuthSimpleResponse
                       {
                           Success = false,
                           Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)response.StatusCode}")
                       };
            return new AuthSimpleResult
            {
                Success = response.IsSuccessStatusCode && data.Success,
                Message = data.Message ?? string.Empty
            };
        }

        public async Task<AuthSimpleResult> ResetPasswordAsync(string serverUrl, string email, string code, string newPassword)
        {
            var url = BuildUrl(serverUrl, "/api/auth/forgot_password/reset");
            var payload = new
            {
                Email = email,
                Code = code,
                NewPassword = newPassword
            };
            var body = new StringContent(JsonConvert.SerializeObject(payload), Encoding.UTF8, "application/json");
            var response = await _httpClient.PostAsync(url, body);
            var text = await HttpJsonHelper.ReadTextAsync(response);
            var data = HttpJsonHelper.DeserializeObject<AuthSimpleResponse>(text, "Auth.ResetPassword")
                       ?? new AuthSimpleResponse
                       {
                           Success = false,
                           Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)response.StatusCode}")
                       };
            return new AuthSimpleResult
            {
                Success = response.IsSuccessStatusCode && data.Success,
                Message = data.Message ?? string.Empty
            };
        }

        private static string BuildUrl(string baseUrl, string path)
        {
            return $"{baseUrl.TrimEnd('/')}{path}";
        }
    }

    public class AuthRegisterResult
    {
        public bool Success { get; set; }
        public string Message { get; set; } = string.Empty;
    }

    internal class AuthRegisterResponse
    {
        [JsonProperty("Success")]
        public bool Success { get; set; }

        [JsonProperty("Message")]
        public string? Message { get; set; }
    }

    internal class AuthSimpleResponse
    {
        [JsonProperty("Success")]
        public bool Success { get; set; }

        [JsonProperty("Message")]
        public string? Message { get; set; }
    }

    public class AuthLoginResult
    {
        public bool Success { get; set; }
        public string Message { get; set; } = string.Empty;
        public string Token { get; set; } = string.Empty;
        public string UserCode { get; set; } = string.Empty;
        public string UserName { get; set; } = string.Empty;
    }

    internal class AuthLoginResponse
    {
        [JsonProperty("Success")]
        public bool Success { get; set; }

        [JsonProperty("Message")]
        public string? Message { get; set; }

        [JsonProperty("Token")]
        public string? Token { get; set; }

        [JsonProperty("UserCode")]
        public string? UserCode { get; set; }

        [JsonProperty("UserName")]
        public string? UserName { get; set; }
    }

    internal class AuthTokenResponse
    {
        [JsonProperty("Success")]
        public bool Success { get; set; }
    }
}
