using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class RawDataCollectionRecordDto : BaseDto
    {
        public int Id { get; set; }
        public string UId { get; set; } = string.Empty;
        public DateTime CreateDateTime { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? UpdateTime { get; set; }
        public string ShowName { get; set; } = string.Empty;
        public string UserName { get; set; } = string.Empty;
        public int DataStatus { get; set; } = 0;
        public int SyncStatus { get; set; } = 0;
        public DateTime? ServerUpdateTime { get; set; }

        public List<RawDataCollectionPacketDto> Packets { get; set; } = new List<RawDataCollectionPacketDto>();
    }
}
