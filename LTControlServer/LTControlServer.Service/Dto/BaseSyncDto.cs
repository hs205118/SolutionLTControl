using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class BaseSyncDto:BaseDto
    {
        public DateTime ServerUpdateTime { get; set; }

        public string UserCode { get; set; } = string.Empty;

        public int Version { get; set; } = 0;
    }
}
