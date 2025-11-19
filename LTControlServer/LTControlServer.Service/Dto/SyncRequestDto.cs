using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    internal class SyncRequestDto
    {
    }
    // ==================== 请求/响应模型 ====================

    /// <summary>
    /// 同步请求基类
    /// </summary>
    public class SyncRequest
    {
        public string UserName { get; set; } = string.Empty;
        public string DeviceId { get; set; } = string.Empty;
        public DateTime? LastSyncTime { get; set; }
        public int Page { get; set; } = 0;
        public int PageSize { get; set; } = 100;
    }

    /// <summary>
    /// 上传请求模型
    /// </summary>
    public class UploadRequest<T>
    {
        public SyncRequest SyncRequest { get; set; }
        public List<T> Records { get; set; } = new List<T>();
    }

    /// <summary>
    /// 同步响应模型
    /// </summary>
    public class SyncResponse<T>
    {
        public bool Success { get; set; }
        public List<T> Data { get; set; } = new List<T>();
        public int TotalCount { get; set; }
        public int CurrentPage { get; set; }
        public int PageSize { get; set; }
        public bool HasMore { get; set; }
        public DateTime ServerTime { get; set; }
        public string Message { get; set; } = string.Empty;
    }

    /// <summary>
    /// 同步日志查询请求
    /// </summary>
    public class SyncLogQueryRequest
    {
        public DateTime? StartTime { get; set; }
        public DateTime? EndTime { get; set; }
        public string SyncType { get; set; } = string.Empty;
        public string TableName { get; set; } = string.Empty;
        public string UserName { get; set; } = string.Empty;
        public int Page { get; set; } = 0;
        public int PageSize { get; set; } = 50;
    }

    /// <summary>
    /// 同步摘要信息
    /// </summary>
    public class SyncSummary
    {
        public string TableName { get; set; } = string.Empty;
        public int TotalCount { get; set; }
        public int NewCount { get; set; }
        public int UpdatedCount { get; set; }
        public int DeletedCount { get; set; }
        public DateTime? LastSyncTime { get; set; }
    }
}
