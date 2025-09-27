using LTControlServer.Core.Log;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Config;
using Microsoft.Extensions.Logging;
using Quartz.Collection;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Claims;
using System.Text;
using System.Web;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 
    /// </summary>
    public class LanguagesController : ApiBaseController
    {
        /// <summary>
        /// 
        /// </summary>
        public ILanguageService languageService {  get; set; }
        public LanguagesController()
        {
        }

        /// <summary>
        /// 
        /// </summary>
        /// <returns></returns>
        [HttpGet]
        [Route("api/languages/getLanguages")]
        public HttpResponseMessage GetAvailableLanguages()
        {
            var vLanguages = languageService.Query(s=>!s.IsDeleted,
                    item => item.CreateDateTime, false);

            return RetuenJson(new { success = true, data = vLanguages, message = "" });
        }

        /// <summary>
        /// 
        /// </summary>
        /// <param name="uId"></param>
        /// <returns></returns>
        [Route("api/languages/download/{uId}")]
        [HttpGet]
        public HttpResponseMessage DownloadLanguagePack(string uId)
        {
            if (string.IsNullOrEmpty(uId))
            {
                return Request.CreateResponse(HttpStatusCode.BadRequest,
                    new { success = false, message = "参数无效" });
            }

            var vFind = languageService.GetOne(s => !s.IsDeleted && s.UId == uId);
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