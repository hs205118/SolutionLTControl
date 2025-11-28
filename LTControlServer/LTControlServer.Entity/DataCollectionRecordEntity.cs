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
    public class DataCollectionRecordEntity:RootSyncEntity
    {
        public string ShowName { get; set; } = string.Empty;
        public int? MtCode { get; set; }
        public string MtName { get; set; } = string.Empty;
        public int? UniteCode { get; set; }
        public string UniteName { get; set; } = string.Empty;

        // 导航属性
        //public virtual ICollection<DataCollectionPacketEntity> Packets { get; set; }

        public DataCollectionRecordEntity()
        {
            //Packets = new List<DataCollectionPacketEntity>();
            
        }
    }
}
