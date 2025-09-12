using System;
using System.Collections.Generic;
using System.Linq;
using System.Linq.Expressions;
using System.Web.Mvc;
using LTControlServer.Core.Extentions;
using LTControlServer.Service.Dto;
using LTControlServer.Service.Enum;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    public class MenuController : AdmBaseController
    {

        #region Page
        // GET: Adm/Menu
        public ActionResult Index(int moudleId, int menuId, int btnId)
        {
            GetButtons(menuId);
            return View();
        }

        /// <summary>
        /// 添加
        /// </summary>
        /// <returns></returns>
        public ActionResult Add(int moudleId, int menuId, int btnId)
        {
            ViewBag.ParentMenu = menuService.Query(item => !item.IsDeleted && item.Type != MenuType.按钮, item => item.Id,
                false);
            return View();
        }

        public ActionResult Edit(int moudleId, int menuId, int btnId, int id)
        {
            ViewBag.ParentMenu = menuService.Query(item => !item.IsDeleted && item.Type != MenuType.按钮, item => item.Id,
               false);
            var model = menuService.GetOne(item => item.Id == id);
            return View(model);
        }

        #endregion

        #region Ajax

        [HttpPost]
        public ActionResult Add(string moudleId, string menuId, string btnId, MenuDto dto)
        {
            SetMenuType(ref dto);
            menuService.Add(dto);
#if USE_REDIRECT_TO_ACTION
            /*
            发现这种路由找不到默认路由，会成为：
            /Adm/User/Index?moudleId=xx&menuId=xx&btnId=xx
            这样导致的结果就是在前端页面中，@ViewContext.RouteData.Values拿不到这些数据
            所以当前改成写死的方式
            */
            return RedirectToAction("Index", RouteData.Values);
#else
            return Redirect("/Adm/Menu/Index/" + RouteData.Values["moudleId"]
               + "/" + RouteData.Values["menuId"]
               + "/" + RouteData.Values["btnId"]);
#endif
        }


        [HttpPost]
        public ActionResult Edit(string moudleId, string menuId, string btnId, MenuDto dto)
        {
            SetMenuType(ref dto);
            menuService.Update(dto);
#if USE_REDIRECT_TO_ACTION
            /*
            发现这种路由找不到默认路由，会成为：
            /Adm/User/Index?moudleId=xx&menuId=xx&btnId=xx
            这样导致的结果就是在前端页面中，@ViewContext.RouteData.Values拿不到这些数据
            所以当前改成写死的方式
            */
            return RedirectToAction("Index", RouteData.Values);
#else
            return Redirect("/Adm/Menu/Index/" + RouteData.Values["moudleId"]
               + "/" + RouteData.Values["menuId"]
               + "/" + RouteData.Values["btnId"]);
#endif
        }


        [HttpPost]
        public JsonResult Delete(string moudleId, string menuId, string btnId, List<int> ids)
        {
            var res = new Result<string>();

            if (ids != null && ids.Any())
                res.flag = menuService.DeleteBySetTag(item => ids.Contains(item.Id));

            return Json(res, JsonRequestBehavior.AllowGet);
        }

        

        [HttpGet]
        public JsonResult GetList(string moudleId, string menuId, string btnId,string id)
        {
            //var parentId = id.ToInt();
            //var list = menuService.Query(item => !item.IsDeleted && item.ParentId == parentId, item => item.Id);
            //var dtos = new List<MenuDto>();
            //list.ForEach(item =>
            //{
            //    var dto = new MenuDto
            //    {
            //        id = item.Id.ToString(),
            //        name = item.Name,
            //        type = "folder",
            //        additionalParameters = new AdditionalParameters {id = item.Id.ToString()}
            //    };
            //    dtos.Add(dto);
            //});

            //return Json(dtos, JsonRequestBehavior.AllowGet);

            var queryBase = new QueryBase
            {
                Start = Request["start"].ToInt(),
                Length = Request["length"].ToInt(),
                Draw = Request["draw"].ToInt(),
                SearchKey = Request["keywords"]
            };
            Expression<Func<MenuDto, bool>> exp = item => !item.IsDeleted;
            if (!queryBase.SearchKey.IsBlank())
                exp = exp.And(item => item.Name.Contains(queryBase.SearchKey));

            var dto = menuService.GetWithPages(queryBase, exp, Request["orderBy"], Request["orderDir"]);
            return Json(dto, JsonRequestBehavior.AllowGet);
        }

        void SetMenuType(ref MenuDto dto)
        {
            var parentId = dto.ParentId;
            var parent = menuService.GetOne(item => item.Id == parentId);
            if (parentId<=0|| parent==null)
                dto.Type = MenuType.模块;
            else
            {
                switch (parent.Type)
                {
                    case MenuType.模块:
                        dto.Type = MenuType.菜单;
                        break;
                    case MenuType.菜单:
                        dto.Type = MenuType.按钮;
                        break;
                }
            }
        }

        #endregion
    }
}