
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

            // routes.MapRoute(
            //     "AreaDefault",
            //    "{controller}/{action}/{id}",
            //    new { controller = "User", action = "Login", id = UrlParameter.Optional }, //这里要和Admin块下的默认控制器和action一样  
            //    new[] { "LTControlServer.Web.Areas.Adm.Controllers" }// 这个是你控制器所在命名空间  
            //).DataTokens.Add("area", "Adm");

            routes.MapRoute(
                "AreaDefault",
               "{controller}/{action}/{id}",
               new { controller = "Welcome", action = "Index", id = UrlParameter.Optional }, //这里要和Admin块下的默认控制器和action一样  
               new[] { "LTControlServer.Web.Controllers" }// 这个是你控制器所在命名空间  
           );
        }
        
    }
}
