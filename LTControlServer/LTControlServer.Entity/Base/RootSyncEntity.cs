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
        /// <summary>
        /// 这条数据要对应哪个用户
        /// 对应UserEntity的LoginName
        /// </summary>
        public string UserName { get; set; } = string.Empty;

        public int DataStatus { get; set; } = 0;
        public int SyncStatus { get; set; } = 0;


        public RootSyncEntity() { }
    }
}
