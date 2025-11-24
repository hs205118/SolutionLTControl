using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 表同步摘要
    /// </summary>
    public class TableSyncSummary
    {
        public string TableName { get; set; }
        public int TotalCount { get; set; }
        public int SyncedCount { get; set; }
        public int UnsyncedCount { get; set; }
        public DateTime? LatestServerUpdateTime { get; set; }
    }
}