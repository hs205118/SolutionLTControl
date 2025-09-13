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
        /// <summary>
        /// DataInspectionRecordID对应的ID
        /// 这组数据对应哪个采集记录
        /// </summary>
        public string DataInspectionRecordUId { get; set; }
    }
}
