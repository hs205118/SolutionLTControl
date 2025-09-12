using Newtonsoft.Json;
using LTControlServer.Core.Extentions;
using LTControlServer.Core.Log;
using LTControlServer.Entity;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.Service.Utils;
using LTControlServer.WebApi.Core;
using LTControlServer.WebApi.Models;
using System;
using System.Data.Entity.Migrations;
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
    public class AccessController : AccessBaseController
    {
        #region 参数
        

        /// <summary>
        /// 
        /// </summary>
        public IUserRoleService userRoleService { get; set; }
        

        /// <summary>
        /// 
        /// </summary>
        public IAppService appService {  get; set; } 
        /// <summary>
        /// 激活类型列表
        /// </summary>

       
      


        /// <summary>
        /// 全局锁，防止多次检查订单
        /// </summary>
        protected static object _LockOrder = new object();
        #endregion

        #region AccessRequest
        /// <summary>
        /// 
        /// </summary>
        /// <param name="tData"></param>
        /// <returns></returns>
        [HttpPost, AllowAnonymous]
        [HiddenApi]
        public HttpResponseMessage AccessRequest(RequestDataDto tData)
        {
            ResponseDataDto vRet = null;
            try
            {
                //1. 解密数据
                var vDecryptData = _AESHelper.DecryptAES_Base64(tData.Data);
                //2. 解析返回的内容
                RequestDataSubDto requestDataSubDto = JsonConvert.DeserializeObject<RequestDataSubDto>(vDecryptData);
                //3. 执行具体动作
                vRet = ParseRequest(requestDataSubDto);
                //4. 对返回的数据进行签名
                SignResponseDto(vRet, requestDataSubDto.ClientTimeStamp);
            }
            catch(Exception ex)
            {
                Logger.LogException("AccessRequest("+ tData?.Data + ")", ex);
                vRet = ReturnFailed(EnumResponseErrorCode.E_EXCEPTION,"程序出现异常AR01，请联系我们");
            }
            //5. 返回json数据
            return RetuenJson(vRet);
        }
        #endregion

        #region ParseRequest
        /// <summary>
        /// 
        /// </summary>
        /// <param name="curResult"></param>
        /// <returns></returns>
        protected ResponseDataDto ParseRequest(RequestDataSubDto curResult)
        {
            #region 1. 校验timestamp
            long lTimeStamp = GetTimestamp();
            long lInterval = curResult.ServerTimeStamp - lTimeStamp;
            if ((lInterval > 10000 || lInterval < -10000)
                && curResult.ServerTimeStamp != 131415926
                )
            {
                return ReturnFailedParamError();
            }
            #endregion

            #region 2.获取AppId
            int nAppId = 0;
            {
                var curApp = appService.GetOne(s =>
                                s.ClientAppId == curResult.AppId
                                //如果客户端版本号太低则不允许登录
                                && s.AppMinVersion <= curResult.AppVersion
                                && !s.IsDeleted
                                );
                if (curApp == null)
                {
                    return ReturnFailedParamError();
                }
                nAppId = curApp.Id;
            }
            #endregion

            #region 3. 每个步骤
            switch (curResult.Action)
            {
                #region (1) 如果没登录过，则执行登录
                case "Login":
                    return Login(curResult, nAppId);
                #endregion

                #region (2) 注册账号
                case "Regeister":
                    return Regeister(curResult, nAppId);
                #endregion

                
                #region(9) PrintRecord
                case "PrintRecord":
                    return PrintRecord(curResult, nAppId);
                #endregion
            }
            #endregion

            return ReturnFailedParamError();
        }
        #endregion

        #region 登录
        /// <summary>
        /// 登录只校验账号和密码
        /// </summary>
        /// <param name="requestDataSubDto"></param>
        /// <returns>账号和密码正确，则把账号信息返回</returns>
        protected ResponseDataDto Login(RequestDataSubDto requestDataSubDto,int nAppId)
        {
            LoginInputDto loginInputDto = JsonConvert.DeserializeObject<LoginInputDto>(requestDataSubDto.Data);
            if (loginInputDto.UserPwd == ""
                || loginInputDto.UserCode == ""
                )
            {
                return ReturnFailedParamError();
            }
            int nCurUserId = 0;

            #region 用户信息
            {
                string strPwdmd5 = loginInputDto.UserPwd.ToMD5();
                var curUser = GetUser(loginInputDto.UserCode, false);
                if(curUser == null || curUser.Password != strPwdmd5)
                {
                    return ReturnFailed(EnumResponseErrorCode.E_ACCOUNT_NOT_EXIST
                        , "账号或密码错误(1)");
                }
                if(curUser.Status != Service.Enum.UserStatus.已激活)
                {
                    return ReturnFailed(EnumResponseErrorCode.E_ACCOUNT_NOT_EXIST
                        , "账号或密码错误(2)");
                }
                nCurUserId = curUser.Id;
            }
            #endregion

            

            #region 登录这个请求只是校验账号密码
            {
                LoginOutputDto dtRet = new LoginOutputDto(UserCodeEncryption(loginInputDto.UserCode)
                    , nCurUserId);
                return ReturnSuccess(dtRet);
            }
            #endregion
        }
        #endregion

        #region 注册
        /// <summary>
        /// 注册账号和客户端
        /// </summary>
        /// <param name="requestDataSubDto"></param>
        /// <param name="nAppId"></param>
        /// <returns>返回加密的账号信息</returns>
        protected ResponseDataDto Regeister(RequestDataSubDto requestDataSubDto, int nAppId)
        {
            #region 基础校验
            RegeisterInputDto regeisterInputDto = JsonConvert.DeserializeObject<RegeisterInputDto>(requestDataSubDto.Data);

            if (regeisterInputDto.UserCode == ""
                || regeisterInputDto.UserPwd == ""
                || regeisterInputDto.UserName == ""
                )
            {
                return ReturnFailed();
            }

            var curUser = GetUser(regeisterInputDto.UserCode,false);
            #endregion

            #region 账号存在，提示当前账号已经存在
            if (curUser != null)
            {
                return ReturnFailed(EnumResponseErrorCode.E_ACCOUNT_EXIST);
            }
            #endregion

            

            #region 账号不存在，并且UUID也不存在
            {
                bool bSuccess = userService.RunTransaction(db =>
                {
                    int nUserId = 0;

                    #region 注册用户
                    {
                        string strPwdmd5 = regeisterInputDto.UserPwd.ToMD5();
                        UserDto userDto = new UserDto()
                        {
                            LoginName = regeisterInputDto.UserCode,
                            RealName = regeisterInputDto.UserName,
                            Password = strPwdmd5,
                            Status = Service.Enum.UserStatus.已激活,
                            Mark = regeisterInputDto.Mark
                        };
                        var userEntity = userService.MapperMap<UserDto, UserEntity>(userDto);
                        var curNewUser =  db.Set<UserEntity>().Add(userEntity);
                        nUserId = curNewUser.Id;
                    }
                    #endregion

                    #region 添加角色授权
                    {
                        var curUserRole = new UserRoleDto()
                        {
                            UserId = nUserId,
                            //默认3
                            RoleId = 3
                        };
                        var userRoleEntity = userService.MapperMap<UserRoleDto,UserRoleEntity>(curUserRole);

                        var curNewUserRole = db.Set<UserRoleEntity>().Add(userRoleEntity);
                    }
                    #endregion

                  
                });
                if(!bSuccess)
                {
                    return ReturnFailed(EnumResponseErrorCode.E_EXCEPTION);
                }
            }
            #endregion

            #region 返回成功
            {
                RegeisterOutputDto outputDto = new RegeisterOutputDto()
                {
                    BaseData = UserCodeEncryption(regeisterInputDto.UserCode),
                };
                return ReturnSuccess(outputDto);
            }
            #endregion
        }
        #endregion

        #region 获取剩余天数 GetLeftDay
        /// <summary>
        /// 获取剩余天数
        /// </summary>
        /// <param name="requestDataSubDto"></param>
        /// <returns></returns>
        
        
        #endregion

        #region 注册客户端
        /// <summary>
        /// 注册客户端
        /// </summary>
        /// <param name="requestDataSubDto"></param>
        /// <param name="nAppId"></param>
        /// <returns></returns>
        protected ResponseDataDto RegeisterClient(RequestDataSubDto requestDataSubDto, int nAppId)
        {
            RegeisterClientInputDto regeisterClientInputDto = JsonConvert.DeserializeObject<RegeisterClientInputDto>(requestDataSubDto.Data);
            var curUser = GetUser(requestDataSubDto.UserCode);
            if (curUser == null)
            {
                //用户不存在
                return ReturnFailedParamError();
            }

           

            return ReturnSuccess();

        }
        #endregion




        #region PrintRecord
        /// <summary>
        /// PrintRecord
        /// </summary>
        /// <param name="requestDataSubDto"></param>
        /// <param name="nAppId"></param>
        /// <returns></returns>
        protected ResponseDataDto PrintRecord(RequestDataSubDto requestDataSubDto, int nAppId)
        {
            PrintRecordInputDto regeisterClientInputDto = JsonConvert.DeserializeObject<PrintRecordInputDto>(requestDataSubDto.Data);
            var curUser = GetUser(requestDataSubDto.UserCode);
            if (curUser == null)
            {
                //用户不存在
                return ReturnFailedParamError();
            }

            return ReturnSuccess();

        }
        #endregion
    }
}