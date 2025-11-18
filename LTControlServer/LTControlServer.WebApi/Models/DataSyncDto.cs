using System;
using System.Collections.Generic;
using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    public class DataSyncDto
    {
    }

    /// <summary>
    /// 同步日志表
    /// </summary>
    [Table("SyncLog")]
    public class SyncLog
    {
        [Key]
        public string Uid { get; set; }

        /// <summary>
        /// 同步触发时间
        /// </summary>
        public DateTime SyncTime { get; set; }

        /// <summary>
        /// 同步类型：Upload(上传) / Download(下载)
        /// </summary>
        [MaxLength(20)]
        public string SyncType { get; set; }

        /// <summary>
        /// 同步的表名
        /// </summary>
        [MaxLength(100)]
        public string TableName { get; set; }

        /// <summary>
        /// 同步记录数量
        /// </summary>
        public int RecordCount { get; set; }

        /// <summary>
        /// 同步状态：Success / Failed / Partial
        /// </summary>
        [MaxLength(20)]
        public string Status { get; set; }

        /// <summary>
        /// 错误信息
        /// </summary>
        public string ErrorMessage { get; set; }

        /// <summary>
        /// 客户端用户名
        /// </summary>
        [MaxLength(100)]
        public string UserName { get; set; }

        /// <summary>
        /// 客户端设备ID
        /// </summary>
        [MaxLength(100)]
        public string DeviceId { get; set; }

        /// <summary>
        /// 同步耗时(毫秒)
        /// </summary>
        public long DurationMs { get; set; }

        /// <summary>
        /// 详细信息(JSON格式)
        /// </summary>
        public string Details { get; set; }
    }

    /// <summary>
    /// 同步摘要信息
    /// </summary>
    public class SyncSummary
    {
        public string TableName { get; set; }
        public int TotalCount { get; set; }
        public int NewCount { get; set; }
        public int UpdatedCount { get; set; }
        public int DeletedCount { get; set; }
        public DateTime? LastSyncTime { get; set; }
    }

    /// <summary>
    /// 同步请求参数
    /// </summary>
    public class SyncRequest
    {
        /// <summary>
        /// 客户端最后同步时间
        /// </summary>
        public DateTime? LastSyncTime { get; set; }

        /// <summary>
        /// 分页页码(从0开始)
        /// </summary>
        public int Page { get; set; } = 0;

        /// <summary>
        /// 每页数量
        /// </summary>
        public int PageSize { get; set; } = 100;

        /// <summary>
        /// 用户名
        /// </summary>
        public string UserName { get; set; }

        /// <summary>
        /// 设备ID
        /// </summary>
        public string DeviceId { get; set; }
    }

    /// <summary>
    /// 同步响应
    /// </summary>
    public class SyncResponse<T>
    {
        public bool Success { get; set; }
        public string Message { get; set; }
        public List<T> Data { get; set; }
        public int TotalCount { get; set; }
        public int CurrentPage { get; set; }
        public int PageSize { get; set; }
        public bool HasMore { get; set; }
        public DateTime ServerTime { get; set; }
    }
}