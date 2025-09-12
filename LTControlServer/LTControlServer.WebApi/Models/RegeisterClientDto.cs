using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class RegeisterClientInputDto:BaseInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string ClientName {  get; set; }
    }


    /// <summary>
    /// 
    /// </summary>
    public class RegeisterClientOutputDto : BaseOutputDto
    {

    }
}