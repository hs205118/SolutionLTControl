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
    public class RawDataCollectionRecordEntity : BaseEntity
    {
        public string ShowName { get; set; } = string.Empty;
        public string UserName { get; set; } = string.Empty;
        public int DataStatus { get; set; } = 0;
        public int SyncStatus { get; set; } = 0;
        public DateTime? ServerUpdateTime { get; set; }

        // 导航属性
        public virtual ICollection<RawDataCollectionPacketEntity> Packets { get; set; }

        public RawDataCollectionRecordEntity()
        {
            Packets = new List<RawDataCollectionPacketEntity>();
        }
    }
}
