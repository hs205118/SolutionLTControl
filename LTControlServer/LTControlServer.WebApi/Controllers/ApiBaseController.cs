using Newtonsoft.Json;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.WebApi.Core;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Web.Http;
using System.Web.Http.Controllers;
using System.Web.Security;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 
    /// </summary>
    public class ApiBaseController : ApiController
    {
        /// <summary>
        /// 
        /// </summary>
        public IUserService userService { get; set; }

        #region 获取服务端TimeStamp，防止因客户端时间不对导致请求出错
        [HttpGet, AllowAnonymous]
        [HiddenApi]
        public HttpResponseMessage GetServerTimestamp()
        {
            long lTimeStamp = GetTimestamp();
            return RetuenJson(new { success = true, timestamp = lTimeStamp });
        }
        #endregion

        protected string CheckJurisdiction(string strAppId, string strToken, long lTimeStamp, out int nUserId)
        {
            nUserId = 0;
            try
            {
                if(string.IsNullOrEmpty(strAppId) || string.IsNullOrEmpty(strToken))
                {
                    return "无效的参数";
                }
                //先判断当前账号是否存在
                var userModel = userService.GetOne(item => item.LoginName == strAppId && !item.IsDeleted);
                if(userModel == null)
                {
                    return "无效的AppId";
                }
                //验证TiemStamp(131415026为了测试方便)
                if(lTimeStamp != 131415926)
                {
                    long lServerTimeStamp = GetTimestamp();
                    long lInterval = lServerTimeStamp - lTimeStamp;
                    if (lInterval > 10000 || lInterval < -10000)
                    {
                        return "无效的TiemStamp";
                    }
                }

                //如果存在，则验证签名
                string strDBMd5 = GetMd5(strAppId + userModel.Password + lTimeStamp.ToString());
                if (strDBMd5.ToUpper() != strToken.ToUpper())
                {
                    return "无效的Token";
                }
                //成功
                nUserId = userModel.Id;
                return "";
            }
            catch (Exception ex)
            {
                return "权限验证失败";
            }
        }

        protected long GetTimestamp()
        {
            DateTime dtStart = TimeZone.CurrentTimeZone.ToLocalTime(new DateTime(1970, 1, 1));
            DateTime dtNow = DateTime.Parse(DateTime.Now.ToString());
            TimeSpan toNow = dtNow.Subtract(dtStart);
            return toNow.Ticks / 10000000;
        }

        

        private string GetMd5(string msg)
        {
            string md5pwd = FormsAuthentication.HashPasswordForStoringInConfigFile(msg, "md5");
            return md5pwd.ToLower();
        }

        protected HttpResponseMessage RetuenJson(object obj)
        {
            string strReturn = JsonConvert.SerializeObject(obj);
            HttpResponseMessage responseMessage =
                new HttpResponseMessage { Content = new StringContent(strReturn, Encoding.GetEncoding("UTF-8"), "text/json") };
            return responseMessage;
        }

        /// <summary>
        /// 返回内容
        /// </summary>
        /// <param name="strReturn"></param>
        /// <returns></returns>
        protected HttpResponseMessage Return(string strReturn)
        {
            HttpResponseMessage responseMessage =
                new HttpResponseMessage { Content = new StringContent(strReturn, Encoding.GetEncoding("UTF-8"), "text/json") };
            return responseMessage;
        }
    }


    
}
