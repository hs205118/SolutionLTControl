using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;

namespace LTBLL.Services
{
    public class DeviceRegistryService : IDeviceRegistryShareService
    {
        private readonly HttpClient _httpClient;

        // 修改时间：2026-06-01  修改原因：支持注入 HttpClient，便于 WPF 侧设备服务的自动化测试
        public DeviceRegistryService(HttpClient? httpClient = null)
        {
            _httpClient = httpClient ?? new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        }

        public async Task<List<DeviceRegistryItem>> GetMyDevicesAsync(string serverUrl, string token)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, "/api/deviceRegistry/myDevices", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<DeviceListResponse>(text, "DeviceRegistry.GetMyDevices")
                       ?? new DeviceListResponse();
            if (!resp.IsSuccessStatusCode || !data.Success)
            {
                return new List<DeviceRegistryItem>();
            }
            return data.Data ?? new List<DeviceRegistryItem>();
        }

        // 修改时间：2026-06-01  修改原因：补充共享邀请列表查询，供 WPF 用户中心查看“共享邀请”
        public async Task<List<DeviceShareInvitationItem>> GetShareInvitationsAsync(string serverUrl, string token)
        {
            var req = CreateAuthorizedRequest(HttpMethod.Get, serverUrl, "/api/deviceRegistry/shareInvitations", token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<ShareInvitationListResponse>(text, "DeviceRegistry.GetShareInvitations")
                       ?? new ShareInvitationListResponse();
            if (!resp.IsSuccessStatusCode || !data.Success)
            {
                return new List<DeviceShareInvitationItem>();
            }
            return data.Data ?? new List<DeviceShareInvitationItem>();
        }

        // 修改时间：2026-06-01  修改原因：补充按设备查询共享关系，供 WPF 与网站共享管理语义对齐
        public async Task<DeviceShareRelationGroup?> GetDeviceShareRelationsAsync(string serverUrl, string token, DeviceRegistryItem ownerDevice)
        {
            var req = CreateAuthorizedRequest(
                HttpMethod.Get,
                serverUrl,
                $"/api/deviceRegistry/deviceShareRelations/{ownerDevice.BusinessDeviceId}",
                token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<DeviceShareRelationsResponse>(text, "DeviceRegistry.GetDeviceShareRelations")
                       ?? new DeviceShareRelationsResponse();
            if (!resp.IsSuccessStatusCode || !data.Success || data.Data is null)
            {
                return null;
            }

            data.Data.Device = ownerDevice;
            foreach (var sharedUser in data.Data.SharedUsers)
            {
                sharedUser.BusinessDeviceId = data.Data.BusinessDeviceId;
            }
            return data.Data;
        }

        // 修改时间：2026-06-01  修改原因：聚合 owner 设备共享关系，过滤“共享给我”的设备
        public async Task<List<DeviceShareRelationGroup>> GetOwnedDeviceShareRelationsAsync(string serverUrl, string token)
        {
            var devices = await GetMyDevicesAsync(serverUrl, token);
            var result = new List<DeviceShareRelationGroup>();
            foreach (var device in devices)
            {
                if (!device.IsOwner)
                {
                    continue;
                }

                var group = await GetDeviceShareRelationsAsync(serverUrl, token, device);
                if (group is not null)
                {
                    result.Add(group);
                }
            }
            return result;
        }

        // 修改时间：2026-06-01  修改原因：补充桌面端接受共享邀请入口，减少对网页页面依赖
        public async Task<ServiceActionResult> AcceptShareInvitationAsync(string serverUrl, string token, int inviteId)
        {
            return await PostShareInvitationActionAsync(serverUrl, token, inviteId, "accept");
        }

        // 修改时间：2026-06-01  修改原因：补充桌面端拒绝共享邀请入口，减少对网页页面依赖
        public async Task<ServiceActionResult> RejectShareInvitationAsync(string serverUrl, string token, int inviteId)
        {
            return await PostShareInvitationActionAsync(serverUrl, token, inviteId, "reject");
        }

        // 修改时间：2026-06-01  修改原因：补充一键解除共享用户入口，供 WPF 当前共享关系列表直接操作
        public async Task<ServiceActionResult> RevokeSharedUserAsync(string serverUrl, string token, string businessDeviceId, int targetUserId)
        {
            var req = CreateAuthorizedRequest(
                HttpMethod.Delete,
                serverUrl,
                $"/api/deviceRegistry/deviceShareRelations/{businessDeviceId}/sharedUsers/{targetUserId}",
                token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "DeviceRegistry.RevokeSharedUser")
                       ?? new CommonResponse { Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)resp.StatusCode}") };
            return new ServiceActionResult
            {
                Success = resp.IsSuccessStatusCode && data.Success,
                Message = data.Message ?? string.Empty,
            };
        }

        // 修改时间：2026-06-01  修改原因：补充一键撤回待处理邀请入口，供 WPF 当前共享关系列表直接操作
        public async Task<ServiceActionResult> CancelPendingInvitationAsync(string serverUrl, string token, string businessDeviceId, int inviteId)
        {
            var req = CreateAuthorizedRequest(
                HttpMethod.Post,
                serverUrl,
                $"/api/deviceRegistry/deviceShareRelations/{businessDeviceId}/pendingInvitations/{inviteId}/cancel",
                token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "DeviceRegistry.CancelPendingInvitation")
                       ?? new CommonResponse { Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)resp.StatusCode}") };
            return new ServiceActionResult
            {
                Success = resp.IsSuccessStatusCode && data.Success,
                Message = data.Message ?? string.Empty,
            };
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
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "DeviceRegistry.CreateManualDevice")
                       ?? new CommonResponse { Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)resp.StatusCode}") };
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
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "DeviceRegistry.BindRelay")
                       ?? new CommonResponse { Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)resp.StatusCode}") };
            if (!resp.IsSuccessStatusCode || !data.Success)
            {
                return data.Message ?? $"HTTP {(int)resp.StatusCode}";
            }
            return "ok";
        }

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

        private class DeviceListResponse
        {
            [JsonProperty("Success")]
            public bool Success { get; set; }

            [JsonProperty("Data")]
            public List<DeviceRegistryItem>? Data { get; set; }
        }

        private class ShareInvitationListResponse
        {
            [JsonProperty("Success")]
            public bool Success { get; set; }

            [JsonProperty("Data")]
            public List<DeviceShareInvitationItem>? Data { get; set; }
        }

        private class DeviceShareRelationsResponse
        {
            [JsonProperty("Success")]
            public bool Success { get; set; }

            [JsonProperty("Data")]
            public DeviceShareRelationGroup? Data { get; set; }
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
                var text = await HttpJsonHelper.ReadTextAsync(resp);
                var data = HttpJsonHelper.DeserializeObject<SyncLocalDeviceResponse>(text, "DeviceRegistry.SyncLocalDevice");
                if (resp.IsSuccessStatusCode && data?.Success == true && !string.IsNullOrWhiteSpace(data.Data?.BusinessDeviceId))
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

        private async Task<ServiceActionResult> PostShareInvitationActionAsync(string serverUrl, string token, int inviteId, string action)
        {
            var req = CreateAuthorizedRequest(
                HttpMethod.Post,
                serverUrl,
                $"/api/deviceRegistry/shareInvitations/{inviteId}/{action}",
                token);
            var resp = await _httpClient.SendAsync(req);
            var text = await HttpJsonHelper.ReadTextAsync(resp);
            var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "DeviceRegistry.ShareInvitationAction")
                       ?? new CommonResponse { Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)resp.StatusCode}") };
            return new ServiceActionResult
            {
                Success = resp.IsSuccessStatusCode && data.Success,
                Message = data.Message ?? string.Empty,
            };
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
        // 修改时间：2026-06-01  修改原因：为 WPF 用户中心补充与网站一致的设备归属/权限摘要文案
        public string OwnershipLabel => UserCenterDisplayFormatter.FormatDeviceOwnershipLabel(this);
        public string PermissionSummary => UserCenterDisplayFormatter.FormatDevicePermissionSummary(this);
        public string AccessSummary => UserCenterDisplayFormatter.FormatDeviceAccessSummary(this);
        public string MetaSummary => UserCenterDisplayFormatter.FormatDeviceMetaSummary(this);
        public string DisplayText => $"{Name} [{OwnershipLabel}] {PermissionSummary}";
    }

    public class DevicePermissionItem
    {
        public string BusinessDeviceId { get; set; } = string.Empty;
        public int UserId { get; set; }
        public string LoginName { get; set; } = string.Empty;
        public string Email { get; set; } = string.Empty;
        public bool IsOwner { get; set; }
        public bool CanView { get; set; }
        public bool CanMeasure { get; set; }
        public bool CanDelete { get; set; }
        public bool CanDownload { get; set; }
        public string? GrantedAt { get; set; }
        public string IdentityLabel => UserCenterDisplayFormatter.FormatDevicePermissionIdentity(this);
        public string PermissionSummary => UserCenterDisplayFormatter.FormatDevicePermissionSummary(this);
        public string DisplayText => $"{IdentityLabel} | 权限：{PermissionSummary}";
    }

    public class DeviceShareInvitationItem
    {
        public int InviteId { get; set; }
        public string Status { get; set; } = string.Empty;
        public string BusinessDeviceId { get; set; } = string.Empty;
        public string DeviceName { get; set; } = string.Empty;
        public string HardwareId { get; set; } = string.Empty;
        public int FromUserId { get; set; }
        public string FromLoginName { get; set; } = string.Empty;
        public string FromRealName { get; set; } = string.Empty;
        public string Time { get; set; } = string.Empty;
        public string StatusLabel => UserCenterDisplayFormatter.FormatShareInvitationStatus(Status);
        public bool CanHandle => string.Equals(Status, "pending", StringComparison.OrdinalIgnoreCase);
        public string SourceSummary => UserCenterDisplayFormatter.FormatShareInvitationSource(this);
    }

    public class DeviceShareRelationGroup
    {
        public string BusinessDeviceId { get; set; } = string.Empty;
        public List<DevicePermissionItem> SharedUsers { get; set; } = new();
        public List<DeviceShareInvitationItem> PendingInvitations { get; set; } = new();
        public DeviceRegistryItem? Device { get; set; }
        public string DeviceName => Device?.Name ?? BusinessDeviceId;
        public string Summary => UserCenterDisplayFormatter.FormatDeviceShareRelationSummary(this);
    }

    public class ServiceActionResult
    {
        public bool Success { get; set; }
        public string Message { get; set; } = string.Empty;
    }
}
