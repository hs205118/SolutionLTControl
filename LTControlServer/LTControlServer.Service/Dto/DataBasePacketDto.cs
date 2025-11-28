using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DataBasePacketDto:BaseSyncDto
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
