using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class CancelPayInputDto : BaseInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public int ClientOrderId { get; set; } = 0;
    }

    /// <summary>
    /// 
    /// </summary>
    public class CancelPayOutputDto : BaseOutputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public bool CancelSuccess { get; set; } = false;
    }
}