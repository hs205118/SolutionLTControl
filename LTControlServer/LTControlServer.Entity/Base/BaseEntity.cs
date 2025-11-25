using System;
using System.Security.Cryptography;

namespace LTControlServer.Entity.Base
{
    public class BaseEntity
    {
        public BaseEntity()
        {
            UId = Guid.NewGuid().ToString("N");
            IsDeleted = false;
            CreateDateTime = DateTime.Now;
            UpdateDateTime = DateTime.Now;
        }

        /// <summary>
        /// 主键
        /// </summary>
        public int Id { get; set; }
        /// <summary>
        /// 为每一条记录创建一个guid，防止其他地方用到
        /// </summary>
        public string UId { get; set; }

        /// <summary>
        /// 创建日期
        /// </summary>
        public DateTime CreateDateTime { get; set; }

        public DateTime? UpdateDateTime { get; set; }

        /// <summary>
        /// 是否删除
        /// </summary>
        public bool IsDeleted { get; set; }
    }
}
