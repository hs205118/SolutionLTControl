using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;
using System.Web.Mvc;
using System.Web.Routing;

namespace LTControlServer.WebApi
{
    public class RouteProvider
    {
        public static void RegisterWebApiRoutes(RouteCollection routes)
        {
            var config = System.Web.Http.GlobalConfiguration.Configuration;
            WebApiConfig.Register(config);

            //routes.IgnoreRoute("{resource}.axd/{*pathInfo}");

            //routes.MapRoute(
            //    name: "Default",
            //    url: "{controller}/{action}/{id}",
            //    defaults: new { controller = "Home", action = "Index", id = UrlParameter.Optional }
            //);
        }
    }
}
