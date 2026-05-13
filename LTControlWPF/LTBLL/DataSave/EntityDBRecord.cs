using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL.DataSave
{
    public class EntityDBRecord: EntityBase
    {
        /// <summary>
        /// 对应的新建的数据库文件名字
        /// </summary>
        public string DBFileName {  get; set; }
    }
}
