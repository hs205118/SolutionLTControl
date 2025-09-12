using LTControlServer.WebApi.Helpers;
using LTControlServer.WebApi.Models;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    public class AuthController : ApiController
    {
        [HttpPost]
        [Route("api/auth/login")]
        public IHttpActionResult Login([FromBody] LoginInputDto req)
        {
            // 这里模拟用户验证
            if (req.UserCode == "admin" && req.UserPwd == "123456")
            {
                var token = JwtHelper.GenerateToken("1", req.UserCode);

                return Ok(new
                {
                    Success = true,
                    Message = "登录成功",
                    Token = token
                });
            }

            return Unauthorized();
        }

        /// <summary>
        /// 
        /// </summary>
        /// <param name="req"></param>
        /// <returns></returns>
        [HttpPost()]
        [Route("api/auth/register")]
        public IHttpActionResult Register([FromBody] LoginInputDto req)
        {
            // 这里模拟用户注册
            // 实际项目中应该检查用户名是否已存在，并将用户信息保存到数据库
            if (string.IsNullOrEmpty(req.UserCode) || string.IsNullOrEmpty(req.UserPwd))
            {
                return Ok(new { Success = false, Message = "用户名和密码不能为空" });
            }

            // 模拟检查用户是否已存在
            if (req.UserCode == "admin")
            {
                return Ok(new { Success = false, Message = "用户名已存在" });
            }

            // 这里应该将用户信息保存到数据库
            return Ok(new
            {
                Success = true,
                Message = "注册成功"
            });
        }
    }
}