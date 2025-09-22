using LTControlServer.Core.Extentions;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Config;
using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Linq.Expressions;
using System.Text;
using System.Web;
using System.Web.Mvc;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    public class SettingConfigController : WebUploadController
    {
        public ILanguageService languageService { get; set; }


        // GET: Adm/File
        public ActionResult Index(int moudleId, int menuId, int btnId)
        {
            GetButtons(menuId);
            return View();
        }
        public ActionResult Add(int moudleId, int menuId, int btnId)
        {
            GetButtons(menuId);
            return View();
        }

        #region Ajax

        [HttpGet]
        public JsonResult GetList(int moudleId, int menuId, int btnId)
        {
            string strUserId = Request["SelectUserList"];
            if (string.IsNullOrEmpty(strUserId))
            {
                strUserId = CurrentUser.Id.ToString();
            }

            var queryBase = new QueryBase
            {
                Start = Request["start"].ToInt(),
                Length = Request["length"].ToInt(),
                Draw = Request["draw"].ToInt(),
                SearchKey = Request["keywords"]
            };
            int nCurrentUserId = int.Parse(strUserId);
            Expression<Func<LanguageDto, bool>> exp = item => !item.IsDeleted;
            //exp = exp.And(item => item.UserId == nCurrentUserId);

            //此处要查询出所有的当前用户的文件
            if (!queryBase.SearchKey.IsBlank())
                exp = exp.And(item => (item.Name.Contains(queryBase.SearchKey) 
                //|| item.Path.Contains(queryBase.SearchKey)
                //|| item.Md5.Contains(queryBase.SearchKey)
                //|| item.CreateDateTime.ToString().Contains(queryBase.SearchKey)
                ));

            var dto = languageService.GetWithPages(queryBase, exp, Request["orderBy"], Request["orderDir"]);
            var res = new ResultDto<LanguageDto>
            {
                start = dto.start,
                length = dto.length,
                recordsTotal = dto.recordsTotal,
                data = dto.data.Select(d => new LanguageDto
                {
                    Id = d.Id,
                    Name = d.Name,
                    //Path = d.Path,
                    //Md5 = d.Md5,
                    //Size = d.Size,
                    CreateDateTime = d.CreateDateTime,
                    IsDeleted = d.IsDeleted
                }).ToList()
            };
            return Json(res, JsonRequestBehavior.AllowGet);
        }

        [HttpPost]
        public JsonResult Delete(string moudleId, string menuId, string btnId, List<int> ids)
        {
            var res = new Result<string>();

            if (ids != null && ids.Any())
                res.flag = languageService.DeleteBySetTag(item => ids.Contains(item.Id));

            return Json(res, JsonRequestBehavior.AllowGet);
        }

        protected override ActionResult ActionSaveFile(string strSaveFilePath, string strFileName, string strLocalMd5)
        {
            throw new NotImplementedException();
        }
        #endregion
    }
}