using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class ResponseDataDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string Id { get; set; } = Guid.NewGuid().ToString(); 
        /// <summary>
        /// 
        /// </summary>
        public bool Success { get; set; } = false;
        /// <summary>
        /// 
        /// </summary>
        public string Message { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string Sign { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public long TimeStamp { get; set; } = 0;
        /// <summary>
        /// 
        /// </summary>
        public string Data { get; set; } = "";

        /// <summary>
        /// 
        /// </summary>
        public EnumResponseErrorCode ErrorCode { get; set; } = EnumResponseErrorCode.E_SUCCESS;
        /// <summary>
        /// 剩余天数
        /// </summary>
        public int LeftDays { get; set; } = 0;
    }

    /// <summary>
    /// 错误码
    /// </summary>
    public enum EnumResponseErrorCode
    {
        /// <summary>
        /// 成功
        /// </summary>
        [Description("成功")]
        E_SUCCESS = 0,

        /// <summary>
        /// 失败
        /// </summary>
        [Description("失败")]
        E_FAILED,

        /// <summary>
        /// 参数错误
        /// </summary>
        [Description("参数无效")]
        E_PARAM_INVALID,

        /// <summary>
        /// 出现异常
        /// </summary>
        [Description("异常")]
        E_EXCEPTION,

        /// <summary>
        /// 账号已经注册
        /// </summary>
        [Description("账号已存在")]
        E_ACCOUNT_EXIST,

        /// <summary>
        /// 账户存在但是客户端不存在
        /// </summary>
        [Description("设备不存在")]
        E_ACCOUNT_EXIST_CLIENT_NOT_EXIST,

        /// <summary>
        /// 账户不存在
        /// </summary>
        [Description("账户不存在")]
        E_ACCOUNT_NOT_EXIST,

        /// <summary>
        /// 客户端被禁用
        /// </summary>
        [Description("设备被禁用")]
        E_CLIENT_FORBIDEN,

        /// <summary>
        /// 客户端被注册了
        /// </summary>
        [Description("设备已被其他账号注册")]
        E_CLIENT_REGEISTERD,

        

        

    }
}