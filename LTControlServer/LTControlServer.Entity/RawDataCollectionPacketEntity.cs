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
    public class RawDataCollectionPacketEntity : DataBasePacketEntity
    {
        public byte[] RawData { get; set; }
        public string RawDataCollectionRecordUId { get; set; } = string.Empty;

        // 导航属性
        //public virtual RawDataCollectionRecordEntity RawDataCollectionRecord { get; set; }

        public RawDataCollectionPacketEntity()
        {
        }
    }
}
