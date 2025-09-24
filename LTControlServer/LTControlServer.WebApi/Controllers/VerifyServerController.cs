using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Web;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 校验URL地址
    /// </summary>
    public class VerifyServerController : ApiBaseController
    {
        /// <summary>
        /// 
        /// </summary>
        /// <returns></returns>
        [HttpGet]
        [Route("api/verifyServer/verify")]
        public HttpResponseMessage Verify()
        {
            //只要能请求到服务器就说明是正确的
            return RetuenJson(new { success = true, message = "VerifyPass" });
        }
    }
}