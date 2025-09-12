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
        public LoginOutputDto() 
        {
        }
    }
    #endregion



}