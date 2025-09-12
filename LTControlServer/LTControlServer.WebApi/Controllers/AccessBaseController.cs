using Newtonsoft.Json;
using LTControlServer.Core.Extentions;
using LTControlServer.Core.Log;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.Service.Enum;
using LTControlServer.Service.Utils;
using LTControlServer.WebApi.Models;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.ServiceModel.Channels;
using System.Text;
using System.Web;
using System.Web.Mvc;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 
    /// </summary>
    public class AccessBaseController : ApiBaseController
    {
        /// <summary>
        /// AES加密解密
        /// </summary>
        protected AESHelper _AESHelper = new AESHelper();

        /// <summary>
        /// 签名
        /// </summary>
        protected CryptoHelper _CryptoHelper = new CryptoHelper();

        

     

        #region 查询一个用户信息
        /// <summary>
        /// 
        /// </summary>
        /// <param name="strUserCode"></param>
        /// <param name="bEncryed"></param>
        /// <returns></returns>
        protected UserDto GetUser(string strUserCode, bool bEncryed = true)
        {
            if(bEncryed)
            {
                strUserCode = UserCodeDecrypt(strUserCode);
            }
            return userService.GetOne(s =>
               s.LoginName == strUserCode
               && !s.IsDeleted
               );
        }
        #endregion

        #region 对UserCode进行加密解密
        /// <summary>
        /// AES加密解密的
        /// </summary>
        protected byte[] ByteKey { get; set; } = Encoding.UTF8.GetBytes("d2a5ftThIkfU9Y68");

        /// <summary>
        /// AES加密解密的
        /// </summary>
        protected byte[] ByteIv = Encoding.UTF8.GetBytes("xcgdaf12b46dd9ac");
        /// <summary>
        /// 
        /// </summary>
        protected AESHelper Aes = new AESHelper();




        /// <summary>
        /// 加密
        /// </summary>
        /// <returns></returns>
        protected string UserCodeEncryption(string strUserCode)
        {
            return Aes.EncryptAES_Base64(strUserCode, ByteKey, ByteIv);
        }

        /// <summary>
        /// 解密
        /// </summary>
        /// <returns></returns>
        protected string UserCodeDecrypt(string strUserCode)
        {
            return Aes.DecryptAES_Base64(strUserCode, ByteKey, ByteIv);
        }
        #endregion

        #region GetClientIp
        /// <summary>
        /// 获取客户端IP
        /// </summary>
        /// <param name="request"></param>
        /// <returns></returns>
        protected string GetClientIp(HttpRequestMessage request)
        {
            try
            {
                if (request.Properties.ContainsKey("MS_HttpContext"))
                {
                    return ((HttpContextWrapper)request.Properties["MS_HttpContext"]).Request.UserHostAddress;
                }
                else if (request.Properties.ContainsKey(RemoteEndpointMessageProperty.Name))
                {
                    RemoteEndpointMessageProperty prop =
                        (RemoteEndpointMessageProperty)request.Properties[RemoteEndpointMessageProperty.Name];
                    return prop.Address;
                }

                Logger.LogError("获取客户端IP失败");
                return "127.0.0.1";
            }
            catch (Exception ex)
            {
                Logger.LogException("获取客户端IP失败", ex);
                return "127.0.0.1";
            }
        }
        #endregion

        #region 返回参数无效
        /// <summary>
        /// 
        /// </summary>
        /// <param name="strMsg"></param>
        /// <returns></returns>
        protected ResponseDataDto ReturnFailedParamError(string strMsg = "参数错误")
        {
            return ReturnFailed(EnumResponseErrorCode.E_PARAM_INVALID, strMsg);
        }
        /// <summary>
        /// 返回错误消息
        /// </summary>
        /// <param name="curErrorCode"></param>
        /// <param name="strMsg"></param>
        /// <returns></returns>
        protected ResponseDataDto ReturnFailed(EnumResponseErrorCode curErrorCode = EnumResponseErrorCode.E_PARAM_INVALID
            , string strMsg = "")
        {
            if (strMsg == "")
            {
                strMsg = curErrorCode.ToDescription();
            }
            return new ResponseDataDto()
            {
                Success = false,
                ErrorCode = curErrorCode,
                Message = strMsg
            };
        }


        /// <summary>
        /// 
        /// </summary>
        /// <typeparam name="T"></typeparam>
        /// <param name="objData"></param>
        /// <returns></returns>
        protected ResponseDataDto ReturnSuccess<T>(T objData)
        {
            var curErrorCode = EnumResponseErrorCode.E_SUCCESS;
            return new ResponseDataDto()
            {
                Success = true,
                ErrorCode = curErrorCode,
                Message = curErrorCode.ToDescription(),
                Data = JsonConvert.SerializeObject(objData)
            };
        }

        /// <summary>
        /// 
        /// </summary>
        /// <param name="curErrorCode"></param>
        /// <param name="nLeftDays"></param>
        /// <returns></returns>
        protected ResponseDataDto ReturnSuccess()
        {
            EnumResponseErrorCode curErrorCode = EnumResponseErrorCode.E_SUCCESS;
            return new ResponseDataDto()
            {
                Success = true,
                ErrorCode = curErrorCode,
                Message = curErrorCode.ToDescription(),
                LeftDays = 0,
                Data = ""
            };
        }
        #endregion

        

        #region SignResponseDto
        /// <summary>
        /// 
        /// </summary>
        /// <param name="curRet"></param>
        /// <param name="lClientTimeStamp"></param>
        protected void SignResponseDto(ResponseDataDto curRet, long lClientTimeStamp)
        {
            //如果是失败，则不生成签名
            if (!curRet.Success)
            {
                return;
            }
            //添加timestamp
            curRet.TimeStamp = lClientTimeStamp;
            //签名
            curRet.Sign = _CryptoHelper.Signature(
                curRet.Id
                + curRet.TimeStamp.ToString()
                + curRet.Data);
        }
        #endregion
    }
}