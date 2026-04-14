using LTControlServer.Service.Abstracts;
using System.Linq;
using System.Net.Http;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    [AllowAnonymous]
    public class PrivacyController : ApiBaseController
    {
        public ISettingConfigService settingConfigService { get; set; }

        /// <summary>
        /// 获取隐私政策版本号
        /// GET api/privacy/version
        /// </summary>
        [HttpGet]
        [Route("api/privacy/version")]
        public HttpResponseMessage GetVersion()
        {
            var config = settingConfigService.GetOne(s => !s.IsDeleted && s.Code == "PrivacyPolicyVersion");
            if (config == null)
            {
                return RetuenJson(new { Success = true, Version = "1.0", UpdatedDate = "" });
            }
            return RetuenJson(new {
                Success = true,
                Version = config.Version,
                UpdatedDate = config.UpdateDateTime.ToString("yyyy-MM-dd HH:mm:ss")
            });
        }
    }
}
