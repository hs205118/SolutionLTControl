using LTControlServer.Core.Extentions;
using LTControlServer.Entity;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.WebApi.Helpers;
using LTControlServer.WebApi.Models;
using System;
using System.Collections.Generic;
using System.Data.Entity;
using System.Linq;
using System.Security.Claims;
using System.Web;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 
    /// </summary>
    public class AuthController : ApiController
    {
        /// <summary>
        /// 
        /// </summary>
        public IUserService userService { get; set; }

        #region Login
        /// <summary>
        /// 
        /// </summary>
        /// <param name="req"></param>
        /// <returns></returns>
        [HttpPost]
        [Route("api/auth/login")]
        public IHttpActionResult Login([FromBody] LoginInputDto req)
        {
            try
            {
                if (string.IsNullOrEmpty(req.UserCode)
                    || string.IsNullOrEmpty(req.UserPwd)
                    )
                {
                    return Ok(new { Success = false, Message = "参数错误" });
                }

                //存储数据
                string strPwdMD5 = req.UserPwd.ToMD5();
                var vFind = userService.GetOne(s => s.LoginName == req.UserCode
                    && s.Password == strPwdMD5
                    && !s.IsDeleted);
                if (vFind == null)
                {
                    return Ok(new { Success = false, Message = "账号或密码错误" });
                }

                var token = JwtHelper.GenerateToken(vFind.Id.ToString(), req.UserCode);

                return Ok(new
                {
                    Success = true,
                    Message = "登录成功",
                    UserName = vFind.RealName,
                    Token = token
                });
            }
            catch (Exception)
            {
                return Ok(new { Success = false, Message = "服务器错误" });
            }
        }
        #endregion

        #region Login
        /// <summary>
        /// 
        /// </summary>
        /// <param name="req"></param>
        /// <returns></returns>
        [HttpGet]
        [Route("api/auth/authToken")]
        public IHttpActionResult authToken()
        {
            try
            {
                var authHeader = Request.Headers.Authorization;
                if (authHeader == null || string.IsNullOrWhiteSpace(authHeader.Parameter))
                {
                    return Ok(new { Success = false, Message = "缺少Authorization头" });
                }

                // 支持 Authorization: Bearer {token}
                var token = authHeader.Parameter;
                var principal = JwtHelper.ValidateToken(token);
                if (principal == null)
                {
                    return Ok(new { Success = false, Message = "无效或已过期的Token" });
                }

                var userId = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
                var userCode = principal.FindFirst(ClaimTypes.Name)?.Value;
                var userName = "";
                try
                {
                    int nUserId = int.Parse(userId);
                    var vFind = userService.GetOne(s => s.Id == nUserId
                    && !s.IsDeleted);
                    if (vFind == null)
                    {
                        return Ok(new { Success = false, Message = "Id不存在" });
                    }
                    userName = vFind.RealName;
                }
                catch (Exception)
                {
                    return Ok(new { Success = false, Message = "Id不存在" });
                }

                
                return Ok(new
                {
                    Success = true,
                    Message = "校验成功",
                    UserId = userId,
                    UserName = userName,
                    UserCode = userCode
                });
            }
            catch (Exception)
            {
                return Ok(new { Success = false, Message = "服务器错误" });
            }
        }
        #endregion

        #region 注册

        /// <summary>
        /// 
        /// </summary>
        /// <param name="req"></param>
        /// <returns></returns>
        [HttpPost()]
        [Route("api/auth/register")]
        public IHttpActionResult Register([FromBody] RegeisterInputDto req)
        {
            try
            {
                if (string.IsNullOrEmpty(req.UserCode) 
                    || string.IsNullOrEmpty(req.UserPwd)
                    || string.IsNullOrEmpty(req.UserName)
                    )
                {
                    return Ok(new { Success = false, Message = "参数错误" });
                }

                //存储数据
                var vFind = userService.GetOne(s=>s.LoginName == req.UserCode);
                if (vFind != null)
                {
                    return Ok(new { Success = false, Message = "账号已存在" });
                }

                bool bSuccess = userService.RunTransaction((DbContext db) =>
                {
                    var userClientEntity = new UserEntity()
                    {
                        LoginName = req.UserCode,
                        RealName = req.UserName,
                        Email = req.Email,
                        Password = req.UserPwd.ToMD5(),
                        Status = 2
                    };
                    UserEntity curNewUser = db.Set<UserEntity>().Add(userClientEntity);

                    //添加默认角色
                    db.Set<UserRoleEntity>().Add(new UserRoleEntity()
                    {
                        UserId = curNewUser.Id,
                        RoleId = 2 //默认普通用户
                    });
                });
                if (!bSuccess)
                {
                    return Ok(new { Success = false, Message = "服务器内部存储存储失败" });
                }

                return Ok(new
                {
                    Success = true,
                    Message = "注册成功"
                });
            }
            catch(Exception)
            {
                return Ok(new { Success = false, Message = "服务器错误" });
            }
        }
        #endregion
    }
}