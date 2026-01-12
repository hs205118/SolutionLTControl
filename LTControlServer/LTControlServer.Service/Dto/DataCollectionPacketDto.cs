using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataCollectionPacketDto : DataBasePacketDto
    {
        public string DataCollectionRecordUId { get; set; } = string.Empty;

        public int? UniteCode { get; set; }
        public string UniteName { get; set; }
    }
}
