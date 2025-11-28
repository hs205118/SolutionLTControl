using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 上传响应
    /// </summary>
    public class SyncUploadResponse
    {
        public bool Success { get; set; }
        public int NewCount { get; set; }
        public int UpdatedCount { get; set; }
        public int SkippedCount { get; set; }
        public int ErrorCount { get; set; }
        public List<SyncError> Errors { get; set; }
        public DateTime ServerTime { get; set; }
        public string Message { get; set; }

        /// <summary>
        /// 成功更新的记录ID列表
        /// </summary>
        public List<string> SuccessRecordUIds { get; set; } = new List<string>();

        /// <summary>
        /// 失败的记录ID列表
        /// </summary>
        public List<string> FailedRecordUIds { get; set; } = new List<string>();
    }

}