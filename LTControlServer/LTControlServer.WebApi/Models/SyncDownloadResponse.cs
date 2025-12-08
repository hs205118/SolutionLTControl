using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 下载响应
    /// </summary>
    public class SyncDownloadResponse<T>
    {
        public bool Success { get; set; }

        public int TotalCount { get; set; } = -1;

        public List<T> Data { get; set; }
        public DateTime ServerTime { get; set; }

        /// <summary>
        /// 本次返回的最后一条记录的 ServerUpdateTime（客户端应记录此值）
        /// </summary>
        public DateTime? LastRecordTime { get; set; }

        /// <summary>
        /// 是否还有更多数据（true 表示需要继续分页请求）
        /// </summary>
        public bool HasMore { get; set; }

        public string Message { get; set; }
    }
}