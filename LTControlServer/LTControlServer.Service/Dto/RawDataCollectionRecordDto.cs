using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class RawDataCollectionRecordDto : RootSyncDto
    {
        public string ShowName { get; set; } = string.Empty;

        public List<RawDataCollectionPacketDto> Packets { get; set; } = new List<RawDataCollectionPacketDto>();
    }
}
