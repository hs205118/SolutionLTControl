using System.Web.Mvc;

namespace LTControlServer.Web.Areas.Adm
{
    public class AdmAreaRegistration : AreaRegistration 
    {
        public override string AreaName 
        {
            get 
            {
                return "Adm";
            }
        }

        public override void RegisterArea(AreaRegistrationContext context)
        {
            context.MapRoute(
                name: "LTControlServer-Default-login",
                url: "Adm/{controller}/{action}/{id}",
                defaults:
                    new
                    {
                        controller = "User",
                        action = "Login",
                        id = UrlParameter.Optional
                    }
                );

           // routes.MapRoute(
           //     "AreaDefault",
           //    "{controller}/{action}/{id}",
           //    new { controller = "User", action = "Login", id = UrlParameter.Optional }, //这里要和Admin块下的默认控制器和action一样  
           //    new[] { "LTControlServer.Web.Areas.Adm.Controllers" }// 这个是你控制器所在命名空间  
           //).DataTokens.Add("area", "Adm");

            context.MapRoute(
                name: "LTControlServer-Default",
                url: "Adm/{controller}/{action}/{moudleId}/{menuId}/{btnId}/{id}",
                defaults:
                    new
                    {
                        controller = "Control",
                        action = "Index",
                        moudleId = UrlParameter.Optional,
                        menuId = UrlParameter.Optional,
                        btnId = UrlParameter.Optional,
                        id = UrlParameter.Optional
                    }
                );

            context.MapRoute(
                name: "LTControlServer-Default-Menu",
                url: "Adm/{controller}/{action}/{moudleId}/{menuId}/{btnId}",
                defaults:
                    new
                    {
                        controller = "Control",
                        action = "Index",
                        moudleId = UrlParameter.Optional,
                        menuId = UrlParameter.Optional,
                        btnId = UrlParameter.Optional
                    }
                );

            context.MapRoute(
                "Adm_default",
                "Adm/{controller}/{action}/{id}",
                new { action = "Index", id = UrlParameter.Optional }
            );
        }
    }
}