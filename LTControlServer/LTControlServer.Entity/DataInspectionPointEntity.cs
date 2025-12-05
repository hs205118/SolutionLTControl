using LTControlServer.Entity.Base;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    /// <summary>
    /// 测试点实体
    /// </summary>
    public class DataInspectionPointEntity: BaseSyncEntity
    {
        public int? MtCode { get; set; }
        public string MtName { get; set; }
        public int? UniteCode { get; set; }
        public string UniteName { get; set; }
        public string DataInspectionRecordUId { get; set; }
        public string PointName { get; set; }
        public string PointMark { get; set; }
        public int? PointOrder { get; set; }
        //List<DataInspectionPacketEntity>? packets;
        public string ShowName { get; set; }

        // 导航属性
        //public virtual DataInspectionRecordEntity DataInspectionRecord { get; set; }
        //public virtual ICollection<DataInspectionPacketEntity> Packets { get; set; }

        public DataInspectionPointEntity()
        {
            //Packets = new List<DataInspectionPacketEntity>();
        }
    }
}
