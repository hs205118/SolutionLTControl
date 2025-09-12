using System;
using System.Linq;
using System.Web.Mvc;
using System.Web.Routing;
using System.Web.Security;
using LTControlServer.Core;
using LTControlServer.Core.Log;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.Service.Enum;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    /// <summary>
    /// AdmBase
    /// </summary>
    public class AdmBaseController : Controller
    {
        public IPageViewService pageViewService { get; set; }
        public IMenuService menuService { get; set; }
        public IUserService userService { get; set; }
        /// <summary>
        /// 当前登录用户
        /// </summary>
        protected UserDto CurrentUser { get; private set; }
        /// <summary>
        /// 是否登录
        /// </summary>
        protected bool IsLogined { get; set; }

        /// <summary>
        /// Initialize
        /// </summary>
        /// <param name="requestContext"></param>
        protected override void Initialize(RequestContext requestContext)
        {
            base.Initialize(requestContext);

            // TODO
            //用户信息处理
            if (User.Identity.IsAuthenticated)
            {
                var user = User.Identity as FormsIdentity;
                CurrentUser = new UserDto
                {
                    Id = Convert.ToInt32(user.Ticket.UserData),
                    LoginName = User.Identity.Name
                };
            }

            IsLogined = CurrentUser != null && CurrentUser.Id > 0;

            ViewRecord(requestContext);
        }

        /// <summary>
        /// 访问记录
        /// </summary>
        /// <param name="_context"></param>
        void ViewRecord(RequestContext _context)
        {
            try
            {
                var dto = new PageViewDto
                {
                    UserId = IsLogined ? CurrentUser.Id : 0,
                    LoginName = IsLogined ? CurrentUser.LoginName : string.Empty,
                    Url = _context.HttpContext.Request.Url.PathAndQuery.ToLower(),
                    IP = WebHelper.GetClientIP()
                };
                pageViewService.Add(dto);
            }
            catch (Exception ex)
            {
                Logger.LogException("访问记录", ex);
            }
        }

        /// <summary>
        /// 获取指定菜单下的按钮
        /// </summary>
        /// <param name="parentId"></param>
        protected virtual void GetButtons(int parentId)
        {
            //获取我的角色
            var userId = CurrentUser.Id;
            var myMenus = userService.GetMyMenus(userId);

            ViewBag.MyButtons = myMenus.Where(item => item.ParentId == parentId && item.Type == MenuType.按钮)
                .OrderBy(item => item.Order)
                .ToList();
        }

        /// <summary>
        /// 前端页面设置时间不成功，所以在此处设置下
        /// </summary>
        /// <returns></returns>
        protected string GetMonthFirstDay()
        {
            DateTime dtNow = DateTime.Now;
            return dtNow.Year.ToString().PadLeft(4, '0') + "-" + dtNow.Month.ToString().PadLeft(2, '0') + "-01";
        }
        protected string GetCurrentDay()
        {
            DateTime dtNow = DateTime.Now;
            return dtNow.Year.ToString().PadLeft(4, '0') + "-" + dtNow.Month.ToString().PadLeft(2, '0') + "-" + dtNow.Day.ToString().PadLeft(2, '0');
        }

        protected string EncryUserId(int nUserId)
        {
            int nLeftId = nUserId;
            int nTotal = 0;
            string strRet = "";
            {
                int nFirst = nLeftId / 100;
                int nTemp = (nFirst + 5) * (nFirst + 4);
                nTotal += nTemp;
                strRet += nTemp.ToString().PadLeft(3, '0');
                nLeftId = nLeftId - nFirst * 100;
            }
            {
                int nFirst = (nLeftId / 10);
                int nTemp = (nFirst + 7) * (nFirst + 3);
                nTotal += nTemp;
                strRet += nTemp.ToString().PadLeft(3, '0');
                nLeftId = nLeftId - nFirst * 10;
            }
            {
                int nFirst = nLeftId;
                int nTemp = (nFirst + 8) * (nFirst + 2);
                nTotal += nTemp;
                strRet += nTemp.ToString().PadLeft(3, '0');
            }
            nTotal = (nTotal * nTotal * nTotal) % 1000;
            return strRet + nTotal.ToString().PadLeft(3, '0'); 
        }
    }
}