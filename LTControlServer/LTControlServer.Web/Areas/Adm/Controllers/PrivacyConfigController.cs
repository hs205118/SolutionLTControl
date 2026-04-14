using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using System;
using System.Web.Mvc;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    // 修改时间：2026-04-15  修改原因：简化为一键升级，自动生成版本号，无需手动输入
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
            // 计算升级次数：版本号格式为 "1.0.N"，取最后一段作为升级次数
            int upgradeCount = 0;
            if (config?.Version != null)
            {
                var parts = config.Version.Split('.');
                if (parts.Length >= 3)
                    int.TryParse(parts[parts.Length - 1], out upgradeCount);
            }
            ViewBag.UpgradeCount = upgradeCount;
            return View();
        }

        /// <summary>
        /// 一键隐私升级：自动递增版本号，触发所有客户端重新弹出隐私政策
        /// </summary>
        [HttpPost]
        public JsonResult UpgradePrivacy()
        {
            var result = new Result<string>();
            try
            {
                var config = settingConfigService.GetOne(s => !s.IsDeleted && s.Code == "PrivacyPolicyVersion");
                string newVersion;

                if (config == null)
                {
                    newVersion = "1.0.1";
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
                    newVersion = IncrementVersion(config.Version);
                    config.Version = newVersion;
                    config.UpdateDateTime = DateTime.Now;
                    result.flag = settingConfigService.Update(config);
                }

                if (result.flag)
                {
                    result.data = newVersion;
                    result.msg = "升级成功";
                }
                else
                {
                    result.msg = "升级失败";
                }
            }
            catch (Exception ex)
            {
                result.msg = "升级失败：" + ex.Message;
            }
            return Json(result);
        }

        /// <summary>
        /// 版本号自动递增：1.0 -> 1.0.1 -> 1.0.2 ...
        /// </summary>
        private string IncrementVersion(string currentVersion)
        {
            if (string.IsNullOrWhiteSpace(currentVersion))
                return "1.0.1";

            var parts = currentVersion.Split('.');
            if (parts.Length >= 3)
            {
                int patch;
                if (int.TryParse(parts[parts.Length - 1], out patch))
                {
                    parts[parts.Length - 1] = (patch + 1).ToString();
                    return string.Join(".", parts);
                }
            }
            return currentVersion + ".1";
        }
    }
}
