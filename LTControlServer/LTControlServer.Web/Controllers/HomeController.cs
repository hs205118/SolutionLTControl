using LitJson;
using LTControlServer.Core.Log;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Config;
using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Net;
using System.Text;
using System.Web;
using System.Web.Mvc;
using System.Web.UI.WebControls;
using System.Xml;

namespace LTControlServer.Web.Controllers
{
    /// <summary>
    /// home page
    /// </summary>
    [AllowAnonymous]
    public class HomeController : Controller
    {
        public IOrderService orderService { get; set; }
        
        public IUserService userService { get; set; }

        protected static string g_strControlName = "Home";

  






















        


    }

    
}