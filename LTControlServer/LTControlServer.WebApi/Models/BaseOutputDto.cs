using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public enum EnumLoginOutputErrorCode
    {
        /// <summary>
        /// 参数错误
        /// </summary>
        E_LOGIN_PARAM_ERROR,
        /// <summary>
        /// 账号存在，也绑定了该设备
        /// </summary>
        E_LOGIN_SUCCESS,
        /// <summary>
        /// 账号不存在，需要注册
        /// </summary>
        E_LOGIN_ACCOUNT_NOT_EXIST,
        /// <summary>
        /// 账号存在，但是该设备被别的账号绑定了
        /// </summary>
        E_LOGIN_CLIENT_REGEISTERD,
        /// <summary>
        /// 账号存在，但是该设备未绑定该账号，且该账号没有被别的设备绑定
        /// </summary>
        E_LOGIN_CLIENT_NOT_EXIST,
    }

    /// <summary>
    /// 账户状态码
    /// </summary>
    

    /// <summary>
    /// 
    /// </summary>
    public class BaseOutputDto
    {
        /// <summary>
        /// 创建一个Id
        /// </summary>
        public string Id {  get; set; } = Guid.NewGuid().ToString();
    }
}