using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL.Services
{
    /// <summary>
    /// 数据看板 REST API 客户端，封装 /api/monitorBoard/* 接口。
    /// 用于 WPF 原生"服务端连接"页签的数据获取与操作。
    /// </summary>
    public class MonitorBoardApiService
    {
        private readonly HttpClient _httpClient;

        public MonitorBoardApiService(HttpClient? httpClient = null)
        {
            _httpClient = httpClient ?? new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        }

        // ── 快照（设备列表 + 实时值） ────────────────────────────────

        /// <summary>
        /// GET /api/monitorBoard/snapshot 返回的设备项。
        /// </summary>
        public class MonitorDeviceItem
        {
            public int DeviceId { get; set; }
            public int BindingId { get; set; }
            public string BusinessDeviceId { get; set; } = string.Empty;
            public string Name { get; set; } = string.Empty;
            public string HardwareId { get; set; } = string.Empty;
            public string SourceType { get; set; } = string.Empty;
            public bool IsOnline { get; set; }
            public string? LastDataTime { get; set; }
            public string? ShowValue { get; set; }
            public long TotalPackets { get; set; }
            public string? BindTime { get; set; }
            public bool IsOwner { get; set; }
            public bool CanDownload { get; set; }
            public bool CanMeasure { get; set; }
            public bool CanDelete { get; set; }
            public MonitorActivationInfo? Activation { get; set; }
            public MonitorMeasurementSessionItem? ActiveMeasurement { get; set; }
        }

        public class MonitorActivationInfo
        {
            public bool IsActive { get; set; }
            public string? ExpireTime { get; set; }
            public string? PlanName { get; set; }
            public bool ActivationCodeEnabled { get; set; }
        }

        public class MonitorSnapshotData
        {
            public List<MonitorDeviceItem> Devices { get; set; } = new();
            public string? ServerTime { get; set; }
            public bool IsAdmin { get; set; }
        }

        public class MonitorMeasurementSessionItem
        {
            public int SessionId { get; set; }
            public string? SessionUid { get; set; }
            public int DeviceId { get; set; }
            public int UserId { get; set; }
            public string? SourceType { get; set; }
            public string? ReportName { get; set; }
            public string? Status { get; set; }
            public string? StartedAt { get; set; }
            public string? PausedAt { get; set; }
            public string? EndedAt { get; set; }
            public string? SavedAt { get; set; }
            public int PacketCount { get; set; }
            public double? MinValue { get; set; }
            public double? MaxValue { get; set; }
            public double? AvgValue { get; set; }
            public string? DeviceName { get; set; }
            public string? HardwareId { get; set; }
        }

        public async Task<MonitorSnapshotData?> SnapshotAsync(string serverUrl, string token)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, "/api/monitorBoard/snapshot", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var wrapper = HttpJsonHelper.DeserializeObject<SnapshotResponse>(text, "MonitorBoard.Snapshot");
            if (!resp.IsSuccessStatusCode || wrapper?.Success != true || wrapper.Data == null)
            {
                Debug.WriteLine($"MonitorBoardApi.Snapshot failed: {resp.StatusCode} {wrapper?.Message}");
                return null;
            }
            return wrapper.Data;
        }

        // ── 历史记录 ──────────────────────────────────────────────────

        public class MonitorHistoryItem
        {
            public string? Time { get; set; }
            public string? TimeIso { get; set; }
            public double Value { get; set; }
            public string? ShowValue { get; set; }
            public int DeviceCode { get; set; }
            public int UnitCode { get; set; }
        }

        public class MonitorHistoryResult
        {
            public List<MonitorHistoryItem> Data { get; set; } = new();
            public List<MonitorHistoryItem> ChartPoints { get; set; } = new();
            public int Total { get; set; }
            public int Pages { get; set; }
            public string? DeviceName { get; set; }
            public string? HardwareId { get; set; }
        }

        public class MonitorActivationRecordItem
        {
            public string? ActionTime { get; set; }
            public string? ActivationTypeLabel { get; set; }
            public int DurationDays { get; set; }
            public string? StartDate { get; set; }
            public string? EndDate { get; set; }
            public string? CardType { get; set; }
            public string? User { get; set; }
            public string? Operator { get; set; }
            public string? Note { get; set; }
        }

        public async Task<List<MonitorActivationRecordItem>> ActivationRecordsAsync(
            string serverUrl, string token, int deviceId)
        {
            var req = CreateAuthorizedRequest(
                HttpMethod.Get,
                serverUrl,
                $"/api/monitorBoard/activationRecords/{deviceId}?page=1&per_page=100",
                token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var jObj = HttpJsonHelper.ParseObject(text, "MonitorBoard.ActivationRecords");
            if (!resp.IsSuccessStatusCode || jObj?["Success"]?.Value<bool>() != true)
            {
                Debug.WriteLine($"MonitorBoardApi.ActivationRecords failed: {resp.StatusCode}");
                return new List<MonitorActivationRecordItem>();
            }
            return jObj["Data"]?.ToObject<List<MonitorActivationRecordItem>>() ?? new();
        }

        public async Task<MonitorHistoryResult?> HistoryAsync(
            string serverUrl, string token, int deviceId,
            int page = 1, int perPage = 200, string? start = null, string? end = null)
        {
            var path = $"/api/monitorBoard/history/{deviceId}?page={page}&per_page={perPage}";
            if (!string.IsNullOrWhiteSpace(start)) path += $"&start={Uri.EscapeDataString(start)}";
            if (!string.IsNullOrWhiteSpace(end)) path += $"&end={Uri.EscapeDataString(end)}";

            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, path, token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var jObj = HttpJsonHelper.ParseObject(text, "MonitorBoard.History");
            if (!resp.IsSuccessStatusCode || jObj?["Success"]?.Value<bool>() != true)
            {
                Debug.WriteLine($"MonitorBoardApi.History failed: {resp.StatusCode}");
                return null;
            }
            return new MonitorHistoryResult
            {
                Data = jObj["Data"]?.ToObject<List<MonitorHistoryItem>>() ?? new(),
                ChartPoints = jObj["ChartPoints"]?.ToObject<List<MonitorHistoryItem>>() ?? new(),
                Total = jObj["Total"]?.Value<int>() ?? 0,
                Pages = jObj["Pages"]?.Value<int>() ?? 1,
                DeviceName = jObj["DeviceName"]?.Value<string>(),
                HardwareId = jObj["HardwareId"]?.Value<string>(),
            };
        }

        // ── 导出 ──────────────────────────────────────────────────────

        public string ExportUri(string serverUrl, string token, int deviceId, int? sessionId = null, string? start = null, string? end = null)
        {
            var uri = $"{serverUrl.TrimEnd('/')}/api/monitorBoard/export/{deviceId}?token={Uri.EscapeDataString(token)}";
            if (sessionId.HasValue) uri += $"&SessionId={sessionId.Value}";
            if (!string.IsNullOrWhiteSpace(start)) uri += $"&start={Uri.EscapeDataString(start)}";
            if (!string.IsNullOrWhiteSpace(end)) uri += $"&end={Uri.EscapeDataString(end)}";
            return uri;
        }

        // ── 激活 ──────────────────────────────────────────────────────

        public async Task<string> ActivateAsync(string serverUrl, string token, string businessDeviceId, string cardCode = "")
        {
            var req = CreateAuthorizedRequest(HttpMethod.Post, serverUrl, "/api/monitorBoard/activate", token);
            req.Content = new StringContent(JsonConvert.SerializeObject(new
            {
                BusinessDeviceId = businessDeviceId,
                CardCode = cardCode
            }), Encoding.UTF8, "application/json");
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "MonitorBoard.Activate");
            return data?.Message ?? $"HTTP {(int)resp.StatusCode}";
        }

        // ── 绑定中转设备 ────────────────────────────────────────────

        public async Task<string> BindRelayAsync(string serverUrl, string token, string hardwareId, string name)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Post, serverUrl, "/api/monitorBoard/bindRelay", token);
            req.Content = new StringContent(JsonConvert.SerializeObject(new
            {
                HardwareId = hardwareId,
                Name = name
            }), Encoding.UTF8, "application/json");
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "MonitorBoard.BindRelay");
            if (!resp.IsSuccessStatusCode || data?.Success != true)
            {
                throw new InvalidOperationException(
                    data?.Message ?? HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)resp.StatusCode}"));
            }
            return data?.Message ?? $"HTTP {(int)resp.StatusCode}";
        }

        // ── 共享设备 ────────────────────────────────────────────────

        public async Task<string> ShareAsync(string serverUrl, string token, List<int> deviceIds, string toLogin)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Post, serverUrl, "/api/monitorBoard/share", token);
            req.Content = new StringContent(JsonConvert.SerializeObject(new
            {
                DeviceIds = deviceIds,
                ToLogin = toLogin
            }), Encoding.UTF8, "application/json");
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "MonitorBoard.Share");
            return data?.Message ?? $"HTTP {(int)resp.StatusCode}";
        }

        // ── 共享邀请 ────────────────────────────────────────────────

        public class MonitorInvitationItem
        {
            public int InviteId { get; set; }
            public string? Status { get; set; }
            public string? BusinessDeviceId { get; set; }
            public string? DeviceName { get; set; }
            public string? HardwareId { get; set; }
            public int FromUserId { get; set; }
            public string? FromLoginName { get; set; }
            public string? FromRealName { get; set; }
            public string? Time { get; set; }
        }

        public async Task<List<MonitorInvitationItem>> InvitationsAsync(string serverUrl, string token)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, "/api/monitorBoard/invitations", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var jObj = HttpJsonHelper.ParseObject(text, "MonitorBoard.Invitations");
            if (!resp.IsSuccessStatusCode || jObj?["Success"]?.Value<bool>() != true) return new();
            return jObj["Data"]?.ToObject<List<MonitorInvitationItem>>() ?? new();
        }

        public async Task<string> InvitationActionAsync(string serverUrl, string token, int inviteId, string action)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Post, serverUrl, $"/api/monitorBoard/invitations/{inviteId}/{action}", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "MonitorBoard.InvitationAction");
            return data?.Message ?? $"HTTP {(int)resp.StatusCode}";
        }

        // ── 解绑 ──────────────────────────────────────────────────────

        public async Task<string> UnbindAsync(string serverUrl, string token, int bindingId)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Post, serverUrl, $"/api/monitorBoard/unbind/{bindingId}", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "MonitorBoard.Unbind");
            return data?.Message ?? $"HTTP {(int)resp.StatusCode}";
        }

        // ── 测量会话与报告 ────────────────────────────────────────────

        public async Task<MonitorMeasurementSessionItem?> ActiveMeasurementAsync(string serverUrl, string token, int deviceId)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, $"/api/monitorBoard/measurement/active/{deviceId}", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var jObj = HttpJsonHelper.ParseObject(text, "MonitorBoard.Measurement.Active");
            if (!resp.IsSuccessStatusCode || jObj?["Success"]?.Value<bool>() != true) return null;
            return jObj["Data"]?.ToObject<MonitorMeasurementSessionItem>();
        }

        public Task<MonitorMeasurementSessionItem?> StartMeasurementAsync(string serverUrl, string token, int deviceId)
        {
            return PostMeasurementActionAsync(serverUrl, token, "/api/monitorBoard/measurement/start", new { DeviceId = deviceId }, "Start");
        }

        public Task<MonitorMeasurementSessionItem?> PauseMeasurementAsync(string serverUrl, string token, int sessionId)
        {
            return PostMeasurementActionAsync(serverUrl, token, "/api/monitorBoard/measurement/pause", new { SessionId = sessionId }, "Pause");
        }

        public Task<MonitorMeasurementSessionItem?> ResumeMeasurementAsync(string serverUrl, string token, int sessionId)
        {
            return PostMeasurementActionAsync(serverUrl, token, "/api/monitorBoard/measurement/resume", new { SessionId = sessionId }, "Resume");
        }

        public Task<MonitorMeasurementSessionItem?> FinishMeasurementAsync(string serverUrl, string token, int sessionId)
        {
            return PostMeasurementActionAsync(serverUrl, token, "/api/monitorBoard/measurement/finish", new { SessionId = sessionId }, "Finish");
        }

        public async Task<MonitorMeasurementSessionItem?> SaveMeasurementAsync(string serverUrl, string token, int sessionId, string reportName)
        {
            return await PostMeasurementActionAsync(
                serverUrl,
                token,
                "/api/monitorBoard/measurement/save",
                new { SessionId = sessionId, ReportName = reportName },
                "Save");
        }

        public async Task<string> DiscardMeasurementAsync(string serverUrl, string token, int sessionId)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Post, serverUrl, "/api/monitorBoard/measurement/discard", token);
            req.Content = new StringContent(JsonConvert.SerializeObject(new { SessionId = sessionId }), Encoding.UTF8, "application/json");
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "MonitorBoard.Measurement.Discard");
            return data?.Message ?? $"HTTP {(int)resp.StatusCode}";
        }

        public async Task<List<MonitorMeasurementSessionItem>> ReportsAsync(string serverUrl, string token, int deviceId)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, $"/api/monitorBoard/reports/{deviceId}", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var jObj = HttpJsonHelper.ParseObject(text, "MonitorBoard.Reports");
            if (!resp.IsSuccessStatusCode || jObj?["Success"]?.Value<bool>() != true) return new();
            return jObj["Data"]?.ToObject<List<MonitorMeasurementSessionItem>>() ?? new();
        }

        public async Task<MonitorHistoryResult?> ReportDetailAsync(string serverUrl, string token, int sessionId)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, $"/api/monitorBoard/report/{sessionId}", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var jObj = HttpJsonHelper.ParseObject(text, "MonitorBoard.ReportDetail");
            if (!resp.IsSuccessStatusCode || jObj?["Success"]?.Value<bool>() != true) return null;
            return new MonitorHistoryResult
            {
                Data = jObj["Data"]?.ToObject<List<MonitorHistoryItem>>() ?? new(),
                ChartPoints = jObj["ChartPoints"]?.ToObject<List<MonitorHistoryItem>>() ?? new(),
                Total = jObj["Total"]?.Value<int>() ?? 0,
                DeviceName = jObj["DeviceName"]?.Value<string>(),
                HardwareId = jObj["HardwareId"]?.Value<string>(),
            };
        }

        public async Task<MonitorHistoryResult?> MeasurementDetailAsync(string serverUrl, string token, int sessionId)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, $"/api/monitorBoard/measurement/detail/{sessionId}", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var jObj = HttpJsonHelper.ParseObject(text, "MonitorBoard.MeasurementDetail");
            if (!resp.IsSuccessStatusCode || jObj?["Success"]?.Value<bool>() != true) return null;
            return new MonitorHistoryResult
            {
                Data = jObj["Data"]?.ToObject<List<MonitorHistoryItem>>() ?? new(),
                ChartPoints = jObj["ChartPoints"]?.ToObject<List<MonitorHistoryItem>>() ?? new(),
                Total = jObj["Total"]?.Value<int>() ?? 0,
                DeviceName = jObj["DeviceName"]?.Value<string>(),
                HardwareId = jObj["HardwareId"]?.Value<string>(),
            };
        }

        private async Task<MonitorMeasurementSessionItem?> PostMeasurementActionAsync(
            string serverUrl,
            string token,
            string path,
            object payload,
            string actionName)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Post, serverUrl, path, token);
            req.Content = new StringContent(JsonConvert.SerializeObject(payload), Encoding.UTF8, "application/json");
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var jObj = HttpJsonHelper.ParseObject(text, $"MonitorBoard.Measurement.{actionName}");
            if (!resp.IsSuccessStatusCode || jObj?["Success"]?.Value<bool>() != true) return null;
            return jObj["Data"]?.ToObject<MonitorMeasurementSessionItem>();
        }

        // ── 辅助方法 ──────────────────────────────────────────────────

        private static HttpRequestMessage CreateAuthorizedRequest(HttpMethod method, string serverUrl, string path, string token)
        {
            var req = new HttpRequestMessage(method, $"{serverUrl.TrimEnd('/')}{path}");
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            return req;
        }

        private class CommonResponse
        {
            [JsonProperty("Success")]
            public bool Success { get; set; }

            [JsonProperty("Message")]
            public string? Message { get; set; }
        }

        private class SnapshotResponse
        {
            [JsonProperty("Success")]
            public bool Success { get; set; }

            [JsonProperty("Message")]
            public string? Message { get; set; }

            [JsonProperty("Data")]
            public MonitorSnapshotData? Data { get; set; }
        }
    }
}
