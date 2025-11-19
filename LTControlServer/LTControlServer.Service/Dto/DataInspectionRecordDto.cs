using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataInspectionRecordDto : BaseDto
    {
        public int Id { get; set; }
        public string UId { get; set; } = string.Empty;
        public DateTime CreateDateTime { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? UpdateTime { get; set; }
        public string UserName { get; set; } = string.Empty;
        public byte[] Photo { get; set; }
        public DateTime? InspectionTime { get; set; }
        public string Location { get; set; } = string.Empty;
        public string InspectionPerson { get; set; } = string.Empty;
        public string InspectionName { get; set; } = string.Empty;
        public string InspectionMark { get; set; } = string.Empty;
        public int DataStatus { get; set; } = 0;
        public int SyncStatus { get; set; } = 0;
        public DateTime? ServerUpdateTime { get; set; }

        public List<DataInspectionPointDto> Points { get; set; } = new List<DataInspectionPointDto>();
    }
}
