using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataCollectionRecordDto : RootSyncDto
    {
        public int Id { get; set; }
        public string ShowName { get; set; } = string.Empty;
        public int? MtCode { get; set; }
        public string MtName { get; set; } = string.Empty;
        public int? UniteCode { get; set; }
        public string UniteName { get; set; } = string.Empty;

        public List<DataCollectionPacketDto> Packets { get; set; } = new List<DataCollectionPacketDto>();
    }
}
