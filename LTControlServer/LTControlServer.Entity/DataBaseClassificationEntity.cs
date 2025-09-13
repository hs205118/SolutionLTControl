using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    public class DataBaseClassificationEntity : Entity.Base.BaseEntity
    {
        /// <summary>
        /// 这个分组是哪个用户的
        /// </summary>
        public int UserId { get; set; }

        /// <summary>
        /// 上级ID
        /// 因为这个表可能在手机端创建与用户关联所以不能直接用Id
        /// </summary>
        public string ParentUId { get; set; }

        /// <summary>
        /// 名称
        /// </summary>
        public string Name { get; set; }

        /// <summary>
        /// 排序越大越靠后
        /// </summary>
        public int Order { get; set; }
    }
}
