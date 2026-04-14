using System;
using System.IO;
using System.Web;
using System.Web.Mvc;
using System.Web.Optimization;
using System.Web.Routing;
using LTControlServer.Service;
using LTControlServer.Service.Data;
using LTControlServer.Web.Jobs;

namespace LTControlServer.Web
{
    public class MvcApplication : HttpApplication
    {
        /// <summary>
        /// Application_Start
        /// </summary>
        protected void Application_Start()
        {
            //MVC相关
            AreaRegistration.RegisterAllAreas();

            FilterConfig.RegisterGlobalFilters(GlobalFilters.Filters);
            RouteConfig.RegisterRoutes(RouteTable.Routes);
            BundleConfig.RegisterBundles(BundleTable.Bundles);

            ////DI 构造函数注入
            //new IocInitializeConstructor().Initialize();
            //属性注入
            new IocInitializeProperties().Initialize();

            //数据库基础数据初始化
            DbInitService.Init();

            //定时任务
            new EmailJobScheduler().Start();


            //AutoMapper
            AutoMapperConfiguration.Config();
            AutoMapperConfiguration.ConfigExt();
        }

        // 修改时间：2026-04-15  修改原因：修复全局错误处理重定向到不存在的 Home/Index，改为 Welcome/Index 并记录日志
        void Application_Error(object sender, EventArgs e)
        {
            Exception ex = Server.GetLastError()?.GetBaseException();
            if (ex != null)
            {
                try
                {
                    LTControlServer.Core.Log.Logger.LogException("Application_Error: " + Request?.Url, ex);
                }
                catch { }
            }
            Server.ClearError();
            Response.Redirect("~/Welcome/Index");
        }
    }
}
