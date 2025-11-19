using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataCollectionPacketDto : BaseDto
    {
        public int Id { get; set; }
        public string UId { get; set; } = string.Empty;
        public DateTime CreateDateTime { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? UpdateTime { get; set; }
        public int? DecimalPlaces { get; set; }
        public decimal? Value { get; set; }
        public string DataCollectionRecordUId { get; set; } = string.Empty;
    }
}
