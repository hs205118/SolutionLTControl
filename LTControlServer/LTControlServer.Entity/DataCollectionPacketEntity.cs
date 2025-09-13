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
        /// <summary>
        /// DataCollectionRecordEntity对应的UID
        /// 这组数据对应哪个采集记录
        /// </summary>
        public string DataCollectionRecordUId { get; set; }
    }
}
