
using LTControlServer.WebApi;
using System.Web.Mvc;
using System.Web.Routing;
namespace LTControlServer.Web
{
    public class RouteConfig
    {
        public static void RegisterRoutes(RouteCollection routes)
        {
            routes.IgnoreRoute("{resource}.axd/{*pathInfo}");

            //注册API路由
            RouteProvider.RegisterWebApiRoutes(routes);

            // 修改时间：2026-04-02  修改原因：默认路由改为 Welcome/Index 主页，登录需点击按钮进入
            // 根路径 → Welcome/Index
            routes.MapRoute(
                "Home",
                "",
                new { controller = "Welcome", action = "Index" },
                new[] { "LTControlServer.Web.Controllers" }
            );

            // Welcome 控制器专属路由（Guide、Privacy 等子页面）
            routes.MapRoute(
                "WelcomePages",
                "Welcome/{action}/{id}",
                new { controller = "Welcome", action = "Index", id = UrlParameter.Optional },
                new[] { "LTControlServer.Web.Controllers" }
            );

            // 修改时间：2026-04-15  修改原因：删除无 Adm 前缀的 AreaDefault 路由，避免 Home/Index 等非 Adm 路由被错误匹配到 Adm 区域
            // Adm 区域路由已在 AdmAreaRegistration 中注册，无需在此重复
        }
        
    }
}
