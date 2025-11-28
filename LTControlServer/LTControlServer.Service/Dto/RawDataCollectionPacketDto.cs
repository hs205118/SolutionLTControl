using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class RawDataCollectionPacketDto : DataBasePacketDto
    {
        public byte[] RawData { get; set; }
        public string RawDataCollectionRecordUId { get; set; } = string.Empty;
    }
}
