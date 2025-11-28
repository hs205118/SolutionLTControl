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
        int? MtCode { get; set; }
        string MtName { get; set; }
        int? UniteCode { get; set; }
        string UniteName { get; set; }
        string DataInspectionRecordUId { get; set; }
        string PointName { get; set; }
        string PointMark { get; set; }
        int? PointOrder { get; set; }
        //List<DataInspectionPacketEntity>? packets;
        string ShowName { get; set; }

        // 导航属性
        //public virtual DataInspectionRecordEntity DataInspectionRecord { get; set; }
        //public virtual ICollection<DataInspectionPacketEntity> Packets { get; set; }

        public DataInspectionPointEntity()
        {
            //Packets = new List<DataInspectionPacketEntity>();
        }
    }
}
