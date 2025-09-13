using LTControlServer.Entity.Base;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    /// <summary>
    /// 数据采集记录，包括N组数据
    /// 将根据UId去识别唯一一组数据
    /// </summary>
    public class DataCollectionRecordEntity:BaseEntity
    {
        /// <summary>
        /// 这组数据在哪个分组下（必定有一个分组）
        /// 而且这个分组必须是用户自己创建的
        /// </summary>
        public string DataCollectionClassificationUId { get; set; }
    }
}
