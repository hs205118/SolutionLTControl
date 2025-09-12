using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class GetLeftDayInputDto:BaseInputDto
    {
        //暂时不用带其他信息
    }

    /// <summary>
    /// 
    /// </summary>
    public class GetLeftDayOutputDto: BaseLeftDayOutputDto
    {
        /// <summary>
        /// 设备信息用于标识这个设备方便查询
        /// </summary>
        public string DeviceName { get; set; } = "";
    }
}