using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    /// <summary>
    /// 数据巡检实体的一个数据包
    /// </summary>
    public class DataInspectionPacketEntity : DataBasePacketEntity
    {
        public int? DecimalPlaces { get; set; }
        public decimal? Value { get; set; }
        public string DataInspectionPointUId { get; set; } = string.Empty;

        // 导航属性
        public virtual DataInspectionPointEntity DataInspectionPoint { get; set; }

        public DataInspectionPacketEntity()
        {
        }
    }
}
