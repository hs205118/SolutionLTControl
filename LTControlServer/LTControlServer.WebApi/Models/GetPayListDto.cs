using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class GetPayListInputDto:BaseInputDto
    {
    }

    /// <summary>
    /// 
    /// </summary>
    public class GetPayListOutputDto : BaseOutputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public List<GetPayListDetailOutputDto> ListDetail { get; set; }  
        
        /// <summary>
        /// 
        /// </summary>
        public GetPayListOutputDto()
        {
            ListDetail = new List<GetPayListDetailOutputDto>();
        }
    }
    /// <summary>
    /// 
    /// </summary>
    public class GetPayListDetailOutputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public int ClientActiveTypeId { get; set; } = 0;
        /// <summary>
        /// 
        /// </summary>
        public string Name { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string ActiveTypeName { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string ValueString { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string MoneyString { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string Message { get; set; } = "";
    }
}