using LTControlServer.Entity;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataInspectionPacketDto : DataBasePacketDto
    {
        public string DataInspectionPointUId { get; set; } = string.Empty;
    }
}
