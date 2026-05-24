using System.Web;
using System.Web.Http;
using LTControlServer.Service;
using LTControlServer.Service.Data;
using LTControlServer.WebApi.App_Start;

namespace LTControlServer.WebApi
{
    public class WebApiApplication : System.Web.HttpApplication
    {
        protected void Application_Start()
        {
            ConnectionStringBootstrap.Apply();
            GlobalConfiguration.Configure(WebApiConfig.Register);
            AutoMapperConfiguration.Config();
            AutoMapperConfiguration.ConfigExt();
            DbInitService.Init();
            DbInitService.WarmUp(HttpContext.Current.Server.MapPath("~/App_Data"));
        }
    }
}
