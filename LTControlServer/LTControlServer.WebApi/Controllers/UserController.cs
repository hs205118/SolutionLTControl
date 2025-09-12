using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
using System.Web;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    [Authorize]
    public class UserController : ApiController
    {
        [HttpGet]
        [Route("api/user/profile")]
        public IHttpActionResult GetProfile()
        {
            var identity = (ClaimsIdentity)User.Identity;
            var userId = identity.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var userName = identity.Name;

            return Ok(new { UserId = userId, UserName = userName });
        }
    }
}