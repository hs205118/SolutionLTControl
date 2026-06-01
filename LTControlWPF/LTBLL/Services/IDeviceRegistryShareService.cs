using System.Collections.Generic;
using System.Threading.Tasks;

namespace LTBLL.Services;

// 修改时间：2026-06-01  修改原因：抽象共享流程依赖，支持 ViewModel 级自动化测试与 HTTP Stub 端到端测试
public interface IDeviceRegistryShareService
{
    Task<List<DeviceShareInvitationItem>> GetShareInvitationsAsync(string serverUrl, string token);

    Task<List<DeviceShareRelationGroup>> GetOwnedDeviceShareRelationsAsync(string serverUrl, string token);

    Task<ServiceActionResult> AcceptShareInvitationAsync(string serverUrl, string token, int inviteId);

    Task<ServiceActionResult> RejectShareInvitationAsync(string serverUrl, string token, int inviteId);

    Task<ServiceActionResult> RevokeSharedUserAsync(string serverUrl, string token, string businessDeviceId, int targetUserId);

    Task<ServiceActionResult> CancelPendingInvitationAsync(string serverUrl, string token, string businessDeviceId, int inviteId);
}