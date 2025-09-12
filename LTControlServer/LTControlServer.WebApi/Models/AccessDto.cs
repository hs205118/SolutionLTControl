using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>

    public class AccessDto
    {
        /// <summary>
        /// AES加密数据，实际是一个json结构
        /// </summary>
        public string Data {  get; set; }

        public long TimeStamp {  get; set; }

        /// <summary>
        /// RSA签名，对 Data和TimeStamp的签名
        /// </summary>
        public string Sign {  get; set; }
    }
}