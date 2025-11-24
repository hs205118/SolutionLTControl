using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataInspectionRecordDto : RootSyncDto
    {
        public int Id { get; set; }
        public byte[] Photo { get; set; }
        public DateTime? InspectionTime { get; set; }
        public string Location { get; set; } = string.Empty;
        public string InspectionPerson { get; set; } = string.Empty;
        public string InspectionName { get; set; } = string.Empty;
        public string InspectionMark { get; set; } = string.Empty;

        public List<DataInspectionPointDto> Points { get; set; } = new List<DataInspectionPointDto>();
    }
}
