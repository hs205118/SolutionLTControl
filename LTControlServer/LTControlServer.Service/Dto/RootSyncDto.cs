using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class RootSyncDto:BaseSyncDto
    {
        public string UserName { get; set; } = string.Empty;

        public int DataStatus { get; set; } = 0;
        public int SyncStatus { get; set; } = 0;

    }
}
