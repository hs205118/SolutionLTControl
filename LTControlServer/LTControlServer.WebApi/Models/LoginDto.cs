using LTControlServer.Service.Utils;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    #region 用户登录
    /// <summary>
    /// 
    /// </summary>
    public class LoginInputDto : BaseInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string UserCode { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public string UserPwd { get; set; }
    }
    #endregion

    #region 登录返回结果
    /// <summary>
    /// 
    /// </summary>
    public class LoginOutputDto : GetLeftDayOutputDto
    {
        /// <summary>
        /// 返回加密后的UserCode
        /// </summary>
        public string BaseData { get; set; } = "";
        /// <summary>
        /// 当前账号Id
        /// </summary>
        public int UserId { get; set; } = 0;

        /// <summary>
        /// 
        /// </summary>
        /// <param name="baseData"></param>
        /// <param name="userId"></param>
        public LoginOutputDto(string baseData, int userId) 
        {
            BaseData = baseData;
            UserId = userId;
        }
    }
    #endregion




    public class LoginDto
    {
        public string AppId { get; set; }
        public string Token { get; set; }
        public long TimeStamp { get; set; }

        /// <summary>
        /// 小程序登录的时候，会用到这个
        /// </summary>
        public string Code { get; set; }
    }

    public class OpenIdDto
    {
        public string code { get; set; }
    }
}