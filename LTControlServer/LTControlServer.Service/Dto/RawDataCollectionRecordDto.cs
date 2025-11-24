using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class RawDataCollectionRecordDto : RootSyncDto
    {
        public int Id { get; set; }
        public DateTime? UpdateTime { get; set; }
        public string ShowName { get; set; } = string.Empty;

        public List<RawDataCollectionPacketDto> Packets { get; set; } = new List<RawDataCollectionPacketDto>();
    }
}
