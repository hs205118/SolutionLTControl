using LTControlServer.Entity.Base;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    /// <summary>
    /// 解析到一个数据包的基础类
    /// </summary>
    public class DataBasePacketEntity:BaseSyncEntity
    {
        /// <summary>
        /// 小数点位数
        /// </summary>
        public int DecimalPlaces { get; set; }

        /// <summary>
        /// 最后对应的值
        /// </summary>
        public double Value { get; set; }
    }
}
