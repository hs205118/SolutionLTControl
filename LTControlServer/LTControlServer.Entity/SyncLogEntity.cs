using LTControlServer.Entity.Base;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    /// <summary>
    /// 数据采集记录，包括N组数据
    /// 将根据UId去识别唯一一组数据
    /// </summary>
    public class SyncLogEntity : BaseEntity
    {
        public DateTime SyncTime { get; set; }
        public string SyncType { get; set; } = string.Empty; // Upload/Download
        public string TableName { get; set; } = string.Empty;
        public string UserName { get; set; } = string.Empty;
        public string DeviceId { get; set; } = string.Empty;
        public int RecordCount { get; set; } = 0;
        public string Status { get; set; } = string.Empty; // Success/Failed/Partial
        public string ErrorMessage { get; set; } = string.Empty;
        public long DurationMs { get; set; } = 0;
        public string Details { get; set; } = string.Empty;

        public SyncLogEntity()
        {
            SyncTime = DateTime.Now;
        }
    }
}
