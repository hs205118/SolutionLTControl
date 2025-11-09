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
        
        /// <summary>
        /// 对应哪个分类下
        /// </summary>
        public string DataInsepectionClassificationUId { get; set; }
        /// <summary>
        /// 巡检照片
        /// </summary>
        public byte[] Photo { get; set; }

        /// <summary>
        /// 巡检时间
        /// </summary>
        public DateTime InsepcetionTime { get; set; }

        /// <summary>
        /// 巡检地址
        /// </summary>
        public string Location { get; set; }

        /// <summary>
        /// 巡检人
        /// </summary>
        public string InspecetionPerson { get; set; }
        /// <summary>
        /// 巡检名称
        /// </summary>
        public string InspecetionName { get; set; }
        /// <summary>
        /// 巡检备注
        /// </summary>
        public string InspecetionMark { get; set; }
    }
}
