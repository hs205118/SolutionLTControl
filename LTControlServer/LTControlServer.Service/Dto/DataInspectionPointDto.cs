using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataInspectionPointDto : BaseSyncDto
    {
        public int? MtCode { get; set; } = 0;
        public string MtName { get; set; } = "";
        public int? UniteCode { get; set; } = 0;
        public string UniteName { get; set; } = "";
        public string DataInspectionRecordUId { get; set; } = "";
        public string PointName { get; set; } = "";
        public string PointMark { get; set; } = "";
        public int? PointOrder { get; set; } = 0;
        //List<DataInspectionPacketEntity>? packets;
        public string ShowName { get; set; } = "";

        public List<DataInspectionPacketDto> Packets { get; set; } = new List<DataInspectionPacketDto>();
    
        public DataInspectionPointDto()
        {

        }
    }
}
