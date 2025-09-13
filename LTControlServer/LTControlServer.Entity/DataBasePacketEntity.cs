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
    public class DataBasePacketEntity:BaseEntity
    {
        /// <summary>
        /// DataCollectionRecordEntity对应的ID
        /// 这组数据对应哪个采集记录
        /// </summary>
        public int DataCollectionRecordID { get; set; }
        /// <summary>
        /// 产品代码
        /// </summary>
        public byte MTCode { get; set; }
        /// <summary>
        /// 产品名称
        /// </summary>
        public string MTName { get; set; }

        /// <summary>
        /// 功能代码
        /// </summary>
        public byte UniteCode { get; set; }

        /// <summary>
        /// 功能名称
        /// </summary>
        public string UniteName { get; set; }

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
