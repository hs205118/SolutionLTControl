using LTControlServer.WebApi.Controllers;
using System;
using System.Collections.Generic;
using System.Configuration;
using System.Linq;
using System.Runtime.InteropServices;
using System.Web.Http;
using System.Web.Http.Cors;

namespace LTControlServer.WebApi
{
    public static class WebApiConfig
    {
        public static void Register(HttpConfiguration config)
        {
            ///允许跨域请求，设置全站都跨域
            var vOrigin = ConfigurationManager.AppSettings["cors:Origin"];
            config.EnableCors(new EnableCorsAttribute(
                ConfigurationManager.AppSettings["cors:Origin"],
                ConfigurationManager.AppSettings["cors:Headers"],
                ConfigurationManager.AppSettings["cors:Methods"]));
            // Web API 配置和服务

            // Web API 路由
            config.MapHttpAttributeRoutes();

            //config.Routes.MapHttpRoute(
            //    name: "Default-Login-Api",
            //    routeTemplate: "api/{controller}/{UserName}/{Password}",
            //    defaults: new {
            //        UserName = RouteParameter.Optional,
            //        Password = RouteParameter.Optional}
            //);

            config.Routes.MapHttpRoute(
                name: "DefaultApi",
                routeTemplate: "api/{controller}/{action}/{id}",
                defaults: new { id = RouteParameter.Optional }
            );

            // 注册 JWT Handler
            config.MessageHandlers.Add(new JwtAuthHandler());

            GlobalConfiguration.Configuration.EnsureInitialized();

            new IocInitializeProperties().Initialize();
        }
    }
}
