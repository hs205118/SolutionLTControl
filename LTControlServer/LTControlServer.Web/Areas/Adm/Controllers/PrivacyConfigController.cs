using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using System;
using System.Web.Mvc;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    public class PrivacyConfigController : AdmBaseController
    {
        public ISettingConfigService settingConfigService { get; set; }

        public ActionResult Index(int moudleId = 0, int menuId = 0, int btnId = 0)
        {
            var config = settingConfigService.GetOne(s => !s.IsDeleted && s.Code == "PrivacyPolicyVersion");
            ViewBag.CurrentVersion = config?.Version ?? "1.0";
            ViewBag.UpdatedDate = config != null
                ? config.UpdateDateTime.ToString("yyyy-MM-dd HH:mm:ss")
                : "-";
            return View();
        }

        [HttpPost]
        public JsonResult UpdateVersion(string newVersion)
        {
            var result = new Result<string>();
            try
            {
                if (string.IsNullOrWhiteSpace(newVersion))
                {
                    result.msg = "版本号不能为空";
                    return Json(result);
                }

                var config = settingConfigService.GetOne(s => !s.IsDeleted && s.Code == "PrivacyPolicyVersion");
                if (config == null)
                {
                    // Create new record
                    var dto = new SettingConfigDto
                    {
                        UId = Guid.NewGuid().ToString(),
                        Code = "PrivacyPolicyVersion",
                        Name = "隐私政策版本",
                        Version = newVersion,
                        CreateDateTime = DateTime.Now,
                        UpdateDateTime = DateTime.Now
                    };
                    result.flag = settingConfigService.Add(dto);
                }
                else
                {
                    config.Version = newVersion;
                    config.UpdateDateTime = DateTime.Now;
                    result.flag = settingConfigService.Update(config);
                }

                result.msg = result.flag ? "更新成功" : "更新失败";
            }
            catch (Exception ex)
            {
                result.msg = "更新失败：" + ex.Message;
            }
            return Json(result);
        }
    }
}
