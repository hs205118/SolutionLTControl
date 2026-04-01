using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;
using System.Web.Mvc;

namespace LTControlServer.Web.Controllers
{
    [AllowAnonymous]
    public class WelcomeController : Controller
    {
        // GET: Welcome
        public ActionResult Index()
        {
            return View();
        }

        // 修改时间：2026-04-02  修改原因：新增功能介绍和隐私政策独立页面
        // GET: Welcome/Guide
        public ActionResult Guide()
        {
            return View();
        }

        // GET: Welcome/Privacy
        public ActionResult Privacy()
        {
            return View();
        }
    }
}