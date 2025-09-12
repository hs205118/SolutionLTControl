using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 剩余时间
    /// </summary>
    public class BaseLeftDayOutputDto : BaseOutputDto
    {
        /// <summary>
        /// 剩余天数
        /// </summary>
        public int LeftDays { get; set; } = 0;

        /// <summary>
        /// 过期时间
        /// </summary>
        public string ExpireTime { get; set; } = "";
    }
}