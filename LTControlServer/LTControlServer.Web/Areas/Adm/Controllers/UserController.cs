using System;
using System.Collections.Generic;
using System.Linq;
using System.Linq.Expressions;
using System.Web.Mvc;
using LTControlServer.Core.Extentions;
using LTControlServer.Core.Log;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    /// <summary>
    /// user
    /// </summary>
    public class UserController : AdmBaseController
    {
        public IUserRoleService userRoleService { get; set; }
       
        #region Page

        // GET: Adm/User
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
            UserDto userDto = new UserDto() 
            {
                
            };
            return View(userDto);
        }

        public ActionResult Edit(int moudleId, int menuId, int btnId, int id)
        {
            var model = userService.GetOne(item => item.Id == id);
            return View(model);
        }

        /// <summary>
        /// 用户角色授权
        /// </summary>
        /// <param name="moudleId"></param>
        /// <param name="menuId"></param>
        /// <param name="btnId"></param>
        /// <param name="id"></param>
        /// <returns></returns>
        public ActionResult Authen(int moudleId, int menuId, int btnId, int id)
        {
            return View();
        }

        // GET: Adm/User/Login
        [HttpGet, AllowAnonymous]
        public ActionResult Login()
        {
            return View();
        }

        /// <summary>
        /// 忘记密码
        /// </summary>
        /// <returns></returns>
        [AllowAnonymous]
        public ActionResult ForgotPwd()
        {
            return View();
        }

        /// <summary>
        /// 注册
        /// </summary>
        /// <returns></returns>
        [AllowAnonymous]
        public ActionResult Reg()
        {
            UserDto userDto = new UserDto()
            {

            };
            return View();
        }

        /// <summary>
        /// 注销
        /// </summary>
        /// <returns></returns>
        public ActionResult Logout()
        {
            if (User.Identity.IsAuthenticated)
            {
                userService.Logout();
            }
            return RedirectToAction("Login");
        }

        public ActionResult ChangePwd(int moudleId, int menuId, int btnId)
        {
            GetButtons(menuId);
            int nCurId = CurrentUser.Id;
            var model = userService.GetOne(item => item.Id == nCurId && !item.IsDeleted);
            if(model == null)
            {
                ModelState.AddModelError("Error", "您要修改的账号不存在");
                return View("ChangePwd");
            }
            ChangePwdDto dto = new ChangePwdDto();
            dto.Id = CurrentUser.Id;
            dto.Name = model.RealName;
            dto.OrigPassword = "";

            return View("ChangePwd", dto);
        }

        [HttpPost]
        public ActionResult ChangePwd(string moudleId, string menuId, string btnId, ChangePwdDto dto)
        {
            int nCurId = CurrentUser.Id;
            string strOrigPwd = dto.OrigPassword.ToMD5();
            var model = userService.GetOne(item => item.Id == nCurId && !item.IsDeleted && item.Password == strOrigPwd);
            if (model == null)
            {
                ModelState.AddModelError("Error", "修改失败：原始密码不正确");
                return View("ChangePwd");
            }
            if(model.Password == dto.Password.ToMD5())
            {
                ModelState.AddModelError("Error", "您要修改的密码和当前设置的密码一样，不需要修改！");
                return View("ChangePwd");
            }
            //正确，修改
            model.Password = dto.Password.ToMD5();
            if(userService.Update(model))
            {
                ModelState.AddModelError("Error", "修改成功");
                return View("ChangePwd");
            }
           else
            {
                ModelState.AddModelError("Error", "修改失败：修改出现异常，修改失败");
                return View("ChangePwd");
            }
        }

        #endregion

        #region Ajax

        [HttpGet]
        public JsonResult GetList(int moudleId, int menuId, int btnId)
        {
            var queryBase = new QueryBase
            {
                Start = Request["start"].ToInt(),
                Length = Request["length"].ToInt(),
                Draw = Request["draw"].ToInt(),
                SearchKey = Request["keywords"]
            };
            Expression<Func<UserDto, bool>> exp = item => !item.IsDeleted;
            if (!queryBase.SearchKey.IsBlank())
                exp = exp.And(item => item.LoginName.Contains(queryBase.SearchKey) || item.RealName.Contains(queryBase.SearchKey));

            var dto = userService.GetWithPages(queryBase, exp, Request["orderBy"], Request["orderDir"]);
            var res = new ResultDto<UserDto>
            {
                start = dto.start,
                length = dto.length,
                recordsTotal = dto.recordsTotal,
                data = dto.data.Select(d => new UserDto
                {
                    UserIdEncy = EncryUserId(d.Id),
                    Id = d.Id,
                    LoginName = d.LoginName,
                    RealName = d.RealName,
                    Email = d.Email,
                    CreateDateTime = d.CreateDateTime,
                    Status = d.Status,
                    IsDeleted = d.IsDeleted,
                }).ToList()
            };
            return Json(res, JsonRequestBehavior.AllowGet);
        }

        #region 获取当前用户的下拉列表（如果是管理员就获取所有用户，如果不是，就获取自己）
        public JsonResult GetCurentUserList()
        {
            int nUserId = CurrentUser.Id;
            var queryBase = new QueryBase
            {
                Start = 0,
                Length = 10,
                Draw = 0,
                SearchKey = null
            };

            var dtoRole = userService.GetMyRoles(queryBase, nUserId);
            bool bAdmin = false;
            for(int nRoleIndex = 0; nRoleIndex < dtoRole.data.Count; nRoleIndex++)
            {
                if(dtoRole.data[nRoleIndex].Id == 1 || dtoRole.data[nRoleIndex].Id == 2)
                {
                    bAdmin = true;
                    break;
                }
            }
            //如果是管理员，则多个用户，否则就只有显示当前用户
            List<UserDto> dto = null;
            if (bAdmin)
            {
                dto = userService.Query(item => !item.IsDeleted, item => item.RealName, false);
                //把当前用户放到第一个位置
                UserDto curUserDto = dto.Find(item => item.Id == nUserId);
                if (curUserDto != null)
                {
                    dto.Remove(curUserDto);
                    dto.Insert(0, curUserDto);
                }
            }
            else
            {
                dto = userService.Query(item => !item.IsDeleted && item.Id == nUserId, item => item.RealName , false);
            } 
            var res = new ResultDto<UserDto>
            {
                recordsTotal = dto.Count,
                data = dto.Select(d => new UserDto
                {
                    Id = d.Id,
                    RealName = d.RealName
                }).ToList()
            };
            return Json(res, JsonRequestBehavior.AllowGet);
        }
        #endregion

        public JsonResult GetAllUsers()
        {
            int nUserId = CurrentUser.Id;
            var dto = userService.Query(item => !item.IsDeleted, item => item.RealName,false);
            //把当前用户放到第一个位置
            UserDto curUserDto = dto.Find(item => item.Id == nUserId);
            if(curUserDto!= null)
            {
                dto.Remove(curUserDto);
                dto.Insert(0, curUserDto);
            }
            var res = new ResultDto<UserDto>
            {
                recordsTotal = dto.Count,
                data = dto.Select(d => new UserDto
                {
                    Id = d.Id,
                    RealName = d.RealName
                }).ToList()
            };
            return Json(res, JsonRequestBehavior.AllowGet);
        }

        [HttpGet]
        public JsonResult GetMyRoles(int moudleId, int menuId, int btnId, int id)
        {
            var queryBase = new QueryBase
            {
                Start = Request["start"].ToInt(),
                Length = Request["length"].ToInt(),
                Draw = Request["draw"].ToInt(),
                SearchKey = Request["keywords"]
            };

            var dto = userService.GetMyRoles(queryBase, id);
            return Json(dto, JsonRequestBehavior.AllowGet);
        }

        [HttpGet]
        public JsonResult GetNotMyRoles(int moudleId, int menuId, int btnId, int id)
        {
            var queryBase = new QueryBase
            {
                Start = Request["start"].ToInt(),
                Length = Request["length"].ToInt(),
                Draw = Request["draw"].ToInt(),
                SearchKey = Request["keywords"]
            };

            var dto = userService.GetNotMyRoles(queryBase, id);
            return Json(dto, JsonRequestBehavior.AllowGet);
        }

        [HttpPost]
        public JsonResult AuthenRole(int moudleId, int menuId, int btnId, int id, List<RoleDto> roles)
        {
            var dto = new Result<string>();
            var userRoles = roles.Select(item => new UserRoleDto {UserId = id, RoleId = item.Id}).ToList();
            dto.flag = userRoleService.Add(userRoles);
            return Json(dto, JsonRequestBehavior.AllowGet);
        }

        [HttpPost]
        public JsonResult UnAuthenRole(string moudleId, string menuId, string btnId, string id, List<RoleDto> roles)
        {
            int nId = int.Parse(id);
            var dto = new Result<string>();
            var roleIds = roles.Select(item => item.Id);
            dto.flag = userRoleService.Delete(item => roleIds.Contains(item.RoleId) && item.UserId == nId);
            return Json(dto, JsonRequestBehavior.AllowGet);
        }

        /// <summary>
        /// 登录
        /// </summary>
        /// <param name="model"></param>
        /// <returns></returns>
        [HttpPost, AllowAnonymous]
        public ActionResult Login(UserDto model)
        {
            var result = userService.Login(model);
            if (result.flag)
            {
                // 检查用户角色，决定跳转目标
                var user = userService.GetOne(item => item.LoginName == model.LoginName && !item.IsDeleted);
                if (user != null)
                {
                    var userRoles = userRoleService.Query(item => !item.IsDeleted && item.UserId == user.Id, item => item.Id, false);
                    bool isAdmin = userRoles.Any(r => r.RoleId == 1);
                    if (!isAdmin)
                    {
                        // 普通用户跳转到数据查看页面
                        return RedirectToAction("CollectionRecords", "UserData", new { moudleId = 0, menuId = 0, btnId = 0 });
                    }
                }
                return RedirectToAction("Index", "Control");
            }
            ModelState.AddModelError("Error", result.msg);
            return View();
        }



        [HttpPost]
        public ActionResult Add(int moudleId, int menuId, int btnId, UserDto dto)
        {
            //先判断用户是否存在
            var model = userService.GetOne(item => item.LoginName == dto.LoginName);
            if(model != null)
            {
                if(model.IsDeleted)
                {
                    //账号已经存在
                    ModelState.AddModelError("Error", "账号‘" + dto.LoginName + "’已经存在，但是被删除过（数据库仍然存储了对应数据），为了保证数据的准确性，不允许再次添加！");
                    return View();
                }
                else
                {
                    //账号已经存在
                    ModelState.AddModelError("Error", "账号‘" + dto.LoginName + "’已经存在，不允许再次添加！");
                    return View();
                }
                
            }

            dto.Password = dto.Password.ToMD5();
            userService.Add(dto);
#if USE_REDIRECT_TO_ACTION
            /*
            发现这种路由找不到默认路由，会成为：
            /Adm/User/Index?moudleId=xx&menuId=xx&btnId=xx
            这样导致的结果就是在前端页面中，@ViewContext.RouteData.Values拿不到这些数据
            所以当前改成写死的方式
            */
            return RedirectToAction("Index", RouteData.Values);
#else
            return Redirect("/Adm/User/Index/" + RouteData.Values["moudleId"]
               + "/" + RouteData.Values["menuId"]
               + "/" + RouteData.Values["btnId"]);
#endif
        }


        [HttpPost]
        public ActionResult Edit(string moudleId, string menuId, string btnId, UserDto dto)
        {
            var old = userService.GetOne(item => item.Id == dto.Id);
            dto.Password = dto.Password.IsBlank() ? old.Password : dto.Password.ToMD5();
            dto.LoginName = old.LoginName;
            userService.Update(dto);
#if USE_REDIRECT_TO_ACTION
            /*
            发现这种路由找不到默认路由，会成为：
            /Adm/User/Index?moudleId=xx&menuId=xx&btnId=xx
            这样导致的结果就是在前端页面中，@ViewContext.RouteData.Values拿不到这些数据
            所以当前改成写死的方式
            */
            return RedirectToAction("Index", RouteData.Values);
#else
            return Redirect("/Adm/User/Index/" + RouteData.Values["moudleId"]
               + "/" + RouteData.Values["menuId"]
               + "/" + RouteData.Values["btnId"]);
#endif
        }


        [HttpPost]
        public JsonResult Delete(int moudleId, int menuId, int btnId, List<int> ids)
        {
            var res = new Result<string>();
            if (ids != null && ids.Contains(CurrentUser.Id))
            {
                res.flag = false;
                res.msg = "您当前要删除的用户中包含自己，无法删除！";
            }
            else
            {
                if (ids != null && ids.Any())
                {
                    //先删除这些用户与角色的关联
                    userRoleService.DeleteBySetTag(item=> ids.Contains(item.UserId));
                    //再删除用户
                    res.flag = userService.DeleteBySetTag(item => ids.Contains(item.Id));
                }
                    
            }

            return Json(res, JsonRequestBehavior.AllowGet);
        }
        [AllowAnonymous]
        public JsonResult GetTestData()
        {
            List<UserDto> users = new List<UserDto>();
            for (int i = 0; i < 5; i++)
            {
                users.Add(new UserDto()
                {
                    LoginName = "i" + i,
                    Id = i
                });
            }
            return Json(users, JsonRequestBehavior.AllowGet);
        }

        #endregion
    }
}