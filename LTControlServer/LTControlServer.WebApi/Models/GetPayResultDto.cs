using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class GetPayResultInputDto : BaseInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public int ClientOrderId { get; set; } = 0;
    }

    /// <summary>
    /// 
    /// </summary>
    public class GetPayResultOutputDto : BaseLeftDayOutputDto
    {
        /// <summary>
        /// 充值成功
        /// </summary>
        public bool PaySuccess { get; set; } = false;
    }
}