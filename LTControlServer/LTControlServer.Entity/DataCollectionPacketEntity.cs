using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    /// <summary>
    /// 数据采集实体的一个数据包
    /// </summary>
    public class DataCollectionPacketEntity:DataBasePacketEntity
    {
        public int? DecimalPlaces { get; set; }
        public decimal? Value { get; set; }
        public string DataCollectionRecordUId { get; set; } = string.Empty;

        // 导航属性
        public virtual DataCollectionRecordEntity DataCollectionRecord { get; set; }

        public DataCollectionPacketEntity()
        {
        }
    }
}
