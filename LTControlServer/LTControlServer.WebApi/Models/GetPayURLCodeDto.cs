using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class GetPayURLCodeInputDto : BaseInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public int ClientActiveTypeId { get; set; } = 0;
    }

    /// <summary>
    /// 
    /// </summary>
    public class GetPayURLCodeOutputDto : BaseOutputDto
    {
        /// <summary>
        /// 对应哪个订单
        /// </summary>
        public int ClientOrderId { get; set; } = 0;
        /// <summary>
        /// 支付二维码
        /// </summary>
        public string UrlCode { get; set; } = "";

        /// <summary>
        /// 
        /// </summary>
        /// <param name="nClientOrderId"></param>
        /// <param name="strUrlCode"></param>
        public GetPayURLCodeOutputDto(int nClientOrderId, string strUrlCode)
        {
            ClientOrderId = nClientOrderId;
            UrlCode = strUrlCode;
        }
    }
}