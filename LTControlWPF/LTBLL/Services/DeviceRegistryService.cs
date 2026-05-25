using Newtonsoft.Json;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;

namespace LTBLL.Services
{
    public class DeviceRegistryService
    {
        private readonly HttpClient _httpClient = new HttpClient();

        public async Task<string> CreateManualDeviceAsync(string serverUrl, string token, string name, string description = "")
        {
            var url = $"{serverUrl.TrimEnd('/')}/api/deviceRegistry/createManualDevice";
            var req = new HttpRequestMessage(HttpMethod.Post, url);
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            req.Content = new StringContent(JsonConvert.SerializeObject(new
            {
                Name = name,
                Description = description
            }), Encoding.UTF8, "application/json");
            var resp = await _httpClient.SendAsync(req);
            var text = await resp.Content.ReadAsStringAsync();
            var data = JsonConvert.DeserializeObject<CommonResponse>(text) ?? new CommonResponse();
            if (!resp.IsSuccessStatusCode || !data.Success)
            {
                return data.Message ?? $"HTTP {(int)resp.StatusCode}";
            }
            return "ok";
        }

        public async Task<string> BindRelayAsync(string serverUrl, string token, string hardwareId, string name = "Relay Device")
        {
            var url = $"{serverUrl.TrimEnd('/')}/api/deviceRegistry/bindRelay";
            var req = new HttpRequestMessage(HttpMethod.Post, url);
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            req.Content = new StringContent(JsonConvert.SerializeObject(new
            {
                HardwareId = hardwareId,
                Name = name
            }), Encoding.UTF8, "application/json");
            var resp = await _httpClient.SendAsync(req);
            var text = await resp.Content.ReadAsStringAsync();
            var data = JsonConvert.DeserializeObject<CommonResponse>(text) ?? new CommonResponse();
            if (!resp.IsSuccessStatusCode || !data.Success)
            {
                return data.Message ?? $"HTTP {(int)resp.StatusCode}";
            }
            return "ok";
        }

        private class CommonResponse
        {
            [JsonProperty("Success")]
            public bool Success { get; set; }

            [JsonProperty("Message")]
            public string? Message { get; set; }
        }
    }
}
