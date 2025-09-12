using LTControlServer.WebApi.Models;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Web;
using System.Web.Mvc;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 定义一些常规的接口
    /// </summary>
    public class GeneralController : ApiBaseController
    {
        #region 获取服务端TimeStamp，防止因客户端时间不对导致请求出错
        /// <summary>
        /// 获取服务端TimeStamp，防止因客户端时间不对导致请求出错，不需要鉴权
        /// </summary>
        /// <returns>new { success = true, timestamp = lTimeStamp }
        /// </returns>
        //[HttpGet, AllowAnonymous]
        //public HttpResponseMessage GetServerTimestamp()
        //{
        //    long lTimeStamp = GetTimestamp();
        //    return RetuenJson(new { success = true, timestamp = lTimeStamp });
        //}
        #endregion

        //public HttpResponseMessage GetServerTimestamp2()
        //{
        //    long lTimeStamp = GetTimestamp();
        //    return RetuenJson(new { success = true, timestamp = lTimeStamp });
        //}
        


        #region 用户登录
        /// <summary>
        /// 用户登录
        /// </summary>
        /// <param name="param">用户登录相关参数</param>
        /// <returns>new { success = false, message = "登录出现异常" }
        /// success为true，表示登录成功
        /// </returns>
        [HttpPost]
        public HttpResponseMessage Login(LoginDto param)
        {
            try
            {
                if (param == null)
                {
                    return RetuenJson(new { success = false, message = "参数错误" });
                }
                int nCurUserId = 0;
                string strRet = CheckJurisdiction(param.AppId, param.Token, param.TimeStamp, out nCurUserId);
                if (strRet != "")
                {
                    return RetuenJson(new { success = false, message = strRet });
                }
                //验证通过
                return RetuenJson(new { success = true, message = "SUCCESS" });
            }
            catch (Exception)
            {
                return RetuenJson(new { success = false, message = "登录出现异常" });
            }
        }
        #endregion
    }
}