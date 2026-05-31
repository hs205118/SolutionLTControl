using Newtonsoft.Json;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;

namespace LTBLL.Services
{
    public class DeviceRegistryService
    {
        private readonly HttpClient _httpClient = new HttpClient();

        public async Task<List<DeviceRegistryItem>> GetMyDevicesAsync(string serverUrl, string token)
        {
            var req = new HttpRequestMessage(HttpMethod.Get, $"{serverUrl.TrimEnd('/')}/api/deviceRegistry/myDevices");
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await resp.Content.ReadAsStringAsync();
            var data = JsonConvert.DeserializeObject<DeviceListResponse>(text) ?? new DeviceListResponse();
            if (!resp.IsSuccessStatusCode || !data.Success)
            {
                return new List<DeviceRegistryItem>();
            }
            return data.Data ?? new List<DeviceRegistryItem>();
        }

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

        private class DeviceListResponse
        {
            [JsonProperty("Success")]
            public bool Success { get; set; }

            [JsonProperty("Data")]
            public List<DeviceRegistryItem>? Data { get; set; }
        }

        // 修改时间：2026-05-28  修改原因：本地设备登录后同步到服务器（幂等接口）
        private class SyncLocalDeviceResponse
        {
            [JsonProperty("Success")]
            public bool Success { get; set; }

            [JsonProperty("Message")]
            public string? Message { get; set; }

            [JsonProperty("Data")]
            public SyncLocalDeviceData? Data { get; set; }
        }

        private class SyncLocalDeviceData
        {
            [JsonProperty("BusinessDeviceId")]
            public string? BusinessDeviceId { get; set; }
        }

        /// <summary>
        /// 将本地设备同步到服务器（幂等），返回服务器分配的 BusinessDeviceId（成功）或 null（失败）。
        /// </summary>
        public async Task<string?> SyncLocalDeviceAsync(string serverUrl, string token, string localDeviceId, string name)
        {
            var url = $"{serverUrl.TrimEnd('/')}/api/deviceRegistry/syncLocalDevice";
            var req = new HttpRequestMessage(HttpMethod.Post, url);
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            req.Content = new StringContent(JsonConvert.SerializeObject(new
            {
                LocalDeviceId = localDeviceId,
                Name = name
            }), System.Text.Encoding.UTF8, "application/json");

            try
            {
                var resp = await _httpClient.SendAsync(req);
                var text = await resp.Content.ReadAsStringAsync();
                var data = JsonConvert.DeserializeObject<SyncLocalDeviceResponse>(text);
                if (data?.Success == true && !string.IsNullOrWhiteSpace(data.Data?.BusinessDeviceId))
                {
                    return data.Data!.BusinessDeviceId;
                }
                return null;
            }
            catch
            {
                return null;
            }
        }
    }

    public class DeviceRegistryItem
    {
        public string DeviceUid { get; set; } = string.Empty;
        public string BusinessDeviceId { get; set; } = string.Empty;
        public string Name { get; set; } = string.Empty;
        public string SourceType { get; set; } = string.Empty;
        public string HardwareId { get; set; } = string.Empty;
        public bool IsOwner { get; set; }
        public bool CanView { get; set; }
        public bool CanMeasure { get; set; }
        public bool CanDelete { get; set; }
        public bool CanDownload { get; set; }
        public string BindingSource { get; set; } = string.Empty;
        public string? LastDataTime { get; set; }
        public long TotalPackets { get; set; }
        public string DisplayText => $"{Name} ({SourceType}) - {BusinessDeviceId}";
    }
}
