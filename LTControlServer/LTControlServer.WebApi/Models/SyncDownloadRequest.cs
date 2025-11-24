using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 下载请求
    /// </summary>
    public class SyncDownloadRequest
    {
        /// <summary>
        /// 客户端最后同步的 ServerUpdateTime（为空则从头开始）
        /// </summary>
        public DateTime? LastSyncTime { get; set; }

        /// <summary>
        /// 用户名过滤（可选）
        /// </summary>
        public string UserName { get; set; }

        /// <summary>
        /// 设备ID（用于日志）
        /// </summary>
        public string DeviceId { get; set; }

        /// <summary>
        /// 页码（从0开始）
        /// </summary>
        public int Page { get; set; } = 0;

        /// <summary>
        /// 每页大小
        /// </summary>
        public int PageSize { get; set; } = 50;
    }
}