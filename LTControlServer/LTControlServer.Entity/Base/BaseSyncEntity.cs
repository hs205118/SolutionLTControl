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
    public class BaseSyncEntity : BaseEntity
    {
        /// <summary>
        /// 这条数据更新到服务器的时间
        /// 与UpdateTime不同
        /// UpdateTime针对的是这条数据的时间，在手机端的
        /// 服务端更新时间是服务端收到这条数据的时间属于服务端管控的
        /// 客户端通过记录当前已经同步的服务端时间来获取所有对应数据
        /// </summary>
        public DateTime ServerUpdateTime { get; set; }
        
    }
}
