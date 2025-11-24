using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity.Base
{
    /// <summary>
    /// 
    /// </summary>
    public class RootSyncEntity:BaseSyncEntity
    {
        public int DataStatus { get; set; } = 0;
        public int SyncStatus { get; set; } = 0;


        public RootSyncEntity() { }
    }
}
