using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class SyncLogDto : BaseDto
    {
        public int Id { get; set; }
        public string UId { get; set; } = string.Empty;
        public DateTime CreateDateTime { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime SyncTime { get; set; }
        public string SyncType { get; set; } = string.Empty;
        public string TableName { get; set; } = string.Empty;
        public string UserName { get; set; } = string.Empty;
        public string DeviceId { get; set; } = string.Empty;
        public int RecordCount { get; set; } = 0;
        public string Status { get; set; } = string.Empty;
        public string ErrorMessage { get; set; } = string.Empty;
        public long DurationMs { get; set; } = 0;
        public string Details { get; set; } = string.Empty;
    }
}
