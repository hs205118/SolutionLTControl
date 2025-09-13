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
    public class DataInspectionPointEntity:BaseEntity
    {
        /// <summary>
        /// 巡检记录UId
        /// </summary>
        public string DataInspectionRecordUId { get; set; }
        /// <summary>
        /// 测试点名称
        /// </summary>
        public string PointName { get; set; }
        /// <summary>
        /// 测试点备注
        /// </summary>
        public string PointMark { get; set; }

        /// <summary>
        /// 测试点顺序，越大越靠后
        /// </summary>
        public int PointOrder { get; set; }
    }
}
