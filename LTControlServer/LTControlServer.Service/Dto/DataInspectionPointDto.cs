using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataInspectionPointDto : BaseDto
    {
        public int Id { get; set; }
        public string UId { get; set; } = string.Empty;
        public DateTime CreateDateTime { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? UpdateTime { get; set; }
        public string DataInspectionRecordUId { get; set; } = string.Empty;
        public string PointName { get; set; } = string.Empty;
        public string PointMark { get; set; } = string.Empty;
        public int PointOrder { get; set; } = 0;
        public string ShowName { get; set; } = string.Empty;
        public int? MtCode { get; set; }
        public string MtName { get; set; } = string.Empty;
        public int? UniteCode { get; set; }
        public string UniteName { get; set; } = string.Empty;

        public List<DataInspectionPacketDto> Packets { get; set; } = new List<DataInspectionPacketDto>();
    }
}
