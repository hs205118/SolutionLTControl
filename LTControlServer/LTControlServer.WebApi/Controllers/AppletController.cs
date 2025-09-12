using LitJson;
using Newtonsoft.Json;
using LTControlServer.Core.Extentions;
using LTControlServer.Entity;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Config;
using LTControlServer.Service.Dto;
using LTControlServer.WebApi.Core;
using LTControlServer.WebApi.Models;
using Quartz.Collection;
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Linq.Expressions;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web;
using System.Web.Http;
using System.Web.Http.Results;
using System.Web.Security;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 小程序
    /// </summary>
    public class AppletController : ApiBaseController
    {
        
       

        /// <summary>
        /// 返回给前端的账号，加一个密码，用于防止用户模拟数据
        /// </summary>
        /// <param name="strUserCode"></param>
        /// <returns></returns>
        private string CreateUserContent(string strUserCode)
        {
            return (strUserCode + "1x67jHg" + strUserCode).ToMD5();
        }
    }

    public class ModelBindingUserList
    {
        public string UserCode { get; set; }

        public string Id { get; set; }

        public DateTime QueryTime { get; set; }

        public ModelBindingUserList()
        {

        }
        public ModelBindingUserList(string strUserCode)
        {
            UserCode = strUserCode;
            Id = GetId(strUserCode);
            QueryTime = DateTime.Now;
        }

        public bool Check()
        {
            string strId = GetId(UserCode);
            return strId == Id;
        }

        private string GetId(string strUserCode)
        {
            return (strUserCode + "1x67jHg" + strUserCode).ToMD5();
        }
    }

    public class ModelGetDetailResponse
    {
        public int TodayFileQty { get; set; }
        /// <summary>
        /// 今日销售数量
        /// </summary>
        public int TodayOrderQty { get; set; }
        /// <summary>
        /// 总金额
        /// </summary>
        public int TodayTotalMoney { get; set; }
    }
}
