using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;

namespace LTBLL.Utils
{
    public class LanguageItem
    {
        public string Code { get; set; }
        public string DisplayName { get; set; }
    }
    public class ConfigData
    {
        #region 数据导出目录
        /// <summary>
        /// 数据导出目录，如果为空，则弹框设置
        /// </summary>
        public string ExportDir {  get; set; } = string.Empty;
        #endregion

        #region 多语言

        public LanguageItem CurrLanguage = new LanguageItem()
        {
            Code = "",
            DisplayName = "简体中文"
        };
        #endregion

        public int OnePacketTimeHour { get; set; } = 0;
        public int OnePacketTimeminute { get; set; } = 0;
        public int OnePacketTimeSecond { get; set; } = 0;

        #region 存取设置

        public string BaudrateArry { get; set; } = "2400;4800;9600";
        #endregion

        #region 窗口设置


        public bool Panel_Max { get; set; }

        public double PanelOffset1 { get; set; }

        public double PanelOffset2 { get; set; }


        public LanguageModel Lng { get; set; } = new LanguageModel();

        public byte Op { get; set; } = 0xCC;
        #endregion

        #region title
        /// <summary>
        /// 标题
        /// </summary>
        public string Title { get; set; } = "测试标题<在Config/setting.xml文件中进行配置>";
        /// <summary>
        /// 副标题
        /// </summary>
        public string SubTitle { get; set; } = "测试副标题<在Config/setting.xml文件中进行配置>";

        #endregion

        #region 用户与服务器
        // 修改时间：2026-05-28  修改原因：默认服务器地址改为本地Python测试服务器
        public string ServerUrl { get; set; } = "http://127.0.0.1:6688";
        public string DashboardUrl { get; set; } = "http://127.0.0.1:6688/api/dashboard/board";
        public string UserToken { get; set; } = string.Empty;
        public string UserCode { get; set; } = string.Empty;
        public string UserName { get; set; } = string.Empty;
        // 修改时间：2026-06-01  修改原因：支持 token 过期后静默续签，避免用户未登出却反复被要求登录
        public string SavedUserCode { get; set; } = string.Empty;
        // 修改时间：2026-06-01  修改原因：保存受保护的密码密文用于自动重登，不保存明文密码
        public string SavedUserPasswordCipher { get; set; } = string.Empty;
        #endregion

        #region 功能启用设置
        public bool EnableLocalMonitorDevices { get; set; } = true;
        public bool EnableServerMonitorDevices { get; set; } = true;
        public bool EnableDataSync { get; set; } = false;
        #endregion

        #region 设置页显示偏好
        public bool AlarmSettingsShowAll { get; set; } = false;
        public bool IgnoreSettingsShowAll { get; set; } = false;
        #endregion
    }
}
