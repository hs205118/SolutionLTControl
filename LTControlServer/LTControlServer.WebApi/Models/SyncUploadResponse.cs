using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    public class SyncUploadResponseId
    {
        public string UId { get; set; }

        public int Version { get; set; }

        public string Message { get; set; }

        public SyncUploadResponseId(string UId, int Version, string message)
        {
            this.UId = UId;
            this.Version = Version;
            Message = message;
        }
    }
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

        public int TotalCount { get; set; }
        public DateTime ServerTime { get; set; }
        public string Message { get; set; }



        /// <summary>
        /// 成功更新的记录ID列表
        /// </summary>
        public List<SyncUploadResponseId> SuccessRecordUIds { get; set; } = new List<SyncUploadResponseId>();

        /// <summary>
        /// 失败的记录ID列表
        /// </summary>
        public List<SyncUploadResponseId> FailedRecordUIds { get; set; } = new List<SyncUploadResponseId>();
    }

}