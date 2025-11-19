using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    /// <summary>
    /// 巡检记录
    /// </summary>
    public class DataInspectionRecordEntity : Entity.Base.BaseEntity
    {

        public string UserName { get; set; } = string.Empty;
        public byte[] Photo { get; set; }
        public DateTime? InspectionTime { get; set; }
        public string Location { get; set; } = string.Empty;
        public string InspectionPerson { get; set; } = string.Empty;
        public string InspectionName { get; set; } = string.Empty;
        public string InspectionMark { get; set; } = string.Empty;
        public int DataStatus { get; set; } = 0;
        public int SyncStatus { get; set; } = 0;
        public DateTime? ServerUpdateTime { get; set; }

        // 导航属性
        public virtual ICollection<DataInspectionPointEntity> Points { get; set; }

        public DataInspectionRecordEntity()
        {
            Points = new List<DataInspectionPointEntity>();
        }
    }
}
