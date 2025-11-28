
using System;

namespace LTControlServer.Service.Dto
{
    /// <summary>
    /// DTO基类
    /// </summary>
    public class BaseDto
    {
        

        /// <summary>
        /// 主键
        /// </summary>
        public int Id { get; set; }

        public string UId { get; set; }

        /// <summary>
        /// 创建时间
        /// </summary>
        public DateTime CreateDateTime { get; set; }
        /// <summary>
        /// 更新时间
        /// </summary>
        public DateTime UpdateDateTime { get; set; }

        /// <summary>
        /// 是否删除
        /// </summary>
        public bool IsDeleted { get; set; }

        public BaseDto()
        {
            Id = 0;
            CreateDateTime = DateTime.Now;
            UpdateDateTime = DateTime.Now;
            IsDeleted = false;
            UId = Guid.NewGuid().ToString();
        }
    }
}
