using LTControlServer.Service.Abstracts;
using System;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    public class HealthController : ApiController
    {
        public IUserService userService { get; set; }

        [HttpGet]
        [Route("api/health")]
        public IHttpActionResult Get()
        {
            try
            {
                if (userService == null)
                {
                    return Ok(new { ok = false, reason = "userService not injected" });
                }

                var count = userService.GetCount(_ => !_.IsDeleted);
                return Ok(new { ok = true, userCount = count });
            }
            catch (Exception ex)
            {
                return Ok(new { ok = false, reason = ex.Message });
            }
        }
    }
}
