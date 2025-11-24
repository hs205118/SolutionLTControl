using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataCollectionPacketDto : BaseSyncDto
    {
        public int Id { get; set; }
        public int? DecimalPlaces { get; set; }
        public decimal? Value { get; set; }
        public string DataCollectionRecordUId { get; set; } = string.Empty;
    }
}
