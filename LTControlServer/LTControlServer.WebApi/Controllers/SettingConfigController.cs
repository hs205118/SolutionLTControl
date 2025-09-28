using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Config;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Web;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    public class SettingConfigController : ApiBaseController
    {
        /// <summary>
        /// 
        /// </summary>
        public ISettingConfigService settingConfigService { get; set; }
        public SettingConfigController()
        {
        }

        /// <summary>
        /// 获取服务器版本号
        /// </summary>
        /// <returns></returns>
        [HttpGet]
        [Route("api/settingConfig/version")]
        public HttpResponseMessage Version()
        {
            var vLanguage = settingConfigService.Query(s => !s.IsDeleted,
                    item => item.CreateDateTime, false)
                .FirstOrDefault();
            if(vLanguage == null)
            {
                return RetuenJson(new { success = false, message = "NoData" });
            }

            return RetuenJson(new { success = true, version = vLanguage.Version, message = "" });
        }

        /// <summary>
        /// 
        /// </summary>
        /// <returns></returns>
        [HttpGet]
        [Route("api/settingConfig/getConfigs")]
        public HttpResponseMessage GetConfigs()
        {
            var vLanguages = settingConfigService.Query(s => !s.IsDeleted,
                    item => item.CreateDateTime, false);

            return RetuenJson(new { success = true, data = vLanguages, message = "" });
        }

        [Route("api/settingConfig/download/{uId}")]
        [HttpGet]
        public HttpResponseMessage DownloadLanguagePack(string uId)
        {
            if (string.IsNullOrEmpty(uId))
            {
                return Request.CreateResponse(HttpStatusCode.BadRequest,
                    new { success = false, message = "参数无效" });
            }

            var vFind = settingConfigService.GetOne(s => !s.IsDeleted && s.UId == uId);
            if (vFind == null)
            {
                return Request.CreateResponse(HttpStatusCode.BadRequest,
                    new { success = false, message = "参数无效" });
            }
            string strLocalPath = Path.Combine(HttpRuntime.AppDomainAppPath,
               DirectoryConfiguration.UploadFileSaveDir);
            var filePath = Path.Combine(strLocalPath,
                vFind.FilePath);

            if (!System.IO.File.Exists(filePath))
            {
                return Request.CreateResponse(HttpStatusCode.NotFound,
                    new { success = false, message = "文件不存在" });
            }

            try
            {
                var content = System.IO.File.ReadAllText(filePath);
                var response = new HttpResponseMessage(HttpStatusCode.OK);
                response.Content = new StringContent(content, Encoding.UTF8, "application/json");
                return response;
            }
            catch (Exception ex)
            {
                return Request.CreateResponse(HttpStatusCode.InternalServerError,
                    new { success = false, message = "内部错误" });
            }
        }

    }
}