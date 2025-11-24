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
        public string DataInspectionRecordUId { get; set; } = string.Empty;
        public string PointName { get; set; } = string.Empty;
        public string PointMark { get; set; } = string.Empty;
        public int PointOrder { get; set; } = 0;
        public string ShowName { get; set; } = string.Empty;
        public int? MtCode { get; set; }
        public string MtName { get; set; } = string.Empty;
        public int? UniteCode { get; set; }
        public string UniteName { get; set; } = string.Empty;

        // 导航属性
        public virtual DataInspectionRecordEntity DataInspectionRecord { get; set; }
        public virtual ICollection<DataInspectionPacketEntity> Packets { get; set; }

        public DataInspectionPointEntity()
        {
            Packets = new List<DataInspectionPacketEntity>();
        }
    }
}
