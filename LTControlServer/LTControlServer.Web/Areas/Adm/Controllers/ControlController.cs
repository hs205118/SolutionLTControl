using System.Web.Mvc;
using LTControlServer.Service.Abstracts;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    public class ControlController : AdmBaseController
    {
        public IRoleMenuService roleMenuService { get; set; }

        public IUserRoleService userRoleService { get; set; }

        // GET: Adm/Control
        public ActionResult Index()
        {
            if (IsLogined)
            {
                //获取拥有的角色
                var userid = CurrentUser.Id;
                ViewBag.MyMenus = userService.GetMyMenus(userid);
            }
            return View();
        }

        /// <summary>
        /// Welcome
        /// </summary>
        /// <returns></returns>
        public ActionResult Welcome()
        {
            return View();
        }
    }
}