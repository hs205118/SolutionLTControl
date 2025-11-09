using LTControlServer.Core.Extentions;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Config;
using LTControlServer.Service.Dto;
using Newtonsoft.Json.Linq;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Linq.Expressions;
using System.Text;
using System.Web;
using System.Web.ApplicationServices;
using System.Web.Mvc;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    public class LanguageController : WebUploadController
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

        #region 操作数据
        
        protected override ActionResult ActionSaveFile(string strSaveFilePath,
            string strFileName, string strLocalMd5)
        {
            //解析获取code
            try
            {
                // 1. 读取文件内容
                string jsonContent;
                using (var reader = new StreamReader(strSaveFilePath))
                {
                    jsonContent = reader.ReadToEnd();
                }

                // 2. 尝试解析 JSON
                JObject obj;
                try
                {
                    obj = JObject.Parse(jsonContent);
                }
                catch
                {
                    return Json(new { Success = false, Message = "不是JSON格式" });
                }
                string strVerifyTag = obj["VerifyTag"]?.ToString();
                if (strVerifyTag == null)
                {
                    return Json(new { Success = false, Message = "缺少字段VerifyTag" });
                }
                if (strVerifyTag != "Language")
                {
                    return Json(new { Success = false, Message = "无效字段VerifyTag:" + strVerifyTag });
                }

                string strName = obj["Name"]?.ToString();
                if (strName == null)
                {
                    return Json(new { Success = false, Message = "缺少字段Name" });
                }
                string strCode = obj["Code"]?.ToString();
                if (strCode == null)
                {
                    return Json(new { Success = false, Message = "缺少字段Code" });
                }
                string strVersion = obj["Version"]?.ToString();

                if (strVersion == null)
                {
                    return Json(new { Success = false, Message = "缺少字段Version" });
                }

                string strPathName = Path.GetFileName(strSaveFilePath);

                var model = languageService.GetOne(item => !item.IsDeleted 
                    && item.Code == strCode);
                if (model == null)
                {
                    //文件不存在，则新建添加
                    LanguageDto dto = new LanguageDto();
                    dto.IsDeleted = false;
                    dto.FileMD5 = strLocalMd5;
                    dto.Name = strName;
                    dto.Code = strCode;
                    dto.Version = strVersion;
                    dto.FileName =strFileName;
                    dto.FilePath = strPathName;

                    bool bSuccess = languageService.Add(dto);
                    if (bSuccess)
                    {
                        return Json(new { Success = true, Message = "" });
                    }
                    else
                    {
                        return Json(new { Success = false, Messsage = "保存到数据库失败！" });
                    }
                }

                {
                    //文件已经存在
                    if(string.Compare(strVersion,model.Version) <= 0)
                    {
                        return Json(new { Success = false, Messsage = "请更新版本信息！" });
                    }


                    model.IsDeleted = false;
                    model.FileMD5 = strLocalMd5;
                    model.Name = strName;
                    model.Code = strCode;
                    model.Version = strVersion;
                    model.FileName = strFileName;
                    model.FilePath = strPathName;
                    //文件以前上传过，但是被删除了，则直接更新最新信息
                    bool bSuccess = languageService.Update(model);
                    if (bSuccess)
                    {
                        return Json(new { Success = true, Message = "" });
                    }
                    else
                    {
                        return Json(new { Success = false, Messsage = "更新到数据库失败！" });
                    }

                }

            }
            catch(Exception ex)
            {
                return Json(new { Success = false, Messsage = "出现异常！" });
            }
        }
        #endregion

        #region 文件下载
        public ActionResult Download(string UId)
        {
            try
            {
                //查询UID
                var vFind = languageService.GetOne(s=>!s.IsDeleted && s.UId== UId);
                if(vFind == null)
                {
                    throw new Exception("下载失败：\r\n您要下载的文件不存在");
                }

                string strLocalDir = Path.Combine(
                    new List<string> {
                    HttpRuntime.AppDomainAppPath,
                DirectoryConfiguration.UploadFileSaveDir,
                vFind.FilePath
                    }.ToArray());
                string strDownloadFilePath = strLocalDir;
                //先判断文件是否存在
                if (!System.IO.File.Exists(strDownloadFilePath))
                {
                    throw new Exception("下载失败：\r\n您要下载的图片不存在");
                }
                //string strExtension = Path.GetExtension(path);
                //文件不存在
                string name = vFind.FileName;
                return File(strDownloadFilePath, "text/plain", name);
            }
            catch (Exception ex)
            {
                byte[] byteArray = System.Text.Encoding.Default.GetBytes(ex.Message.ToString());
                return File(byteArray, "text/plain", "Error.txt");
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
            Expression<Func<LanguageDto, bool>> exp = item => !item.IsDeleted;
           
            //此处要查询出所有的当前用户的文件
            if (!queryBase.SearchKey.IsBlank())
                exp = exp.And(item => (item.Name.Contains(queryBase.SearchKey) 
                || item.FileName.Contains(queryBase.SearchKey)
                || item.Code.Contains(queryBase.SearchKey)
                || item.Name.Contains(queryBase.SearchKey)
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
                    UId = d.UId,
                    Name = d.Name,
                    Code = d.Code,
                    Version = d.Version,
                    FileMD5 = d.FileMD5,
                    FileName = d.FileName,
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
        #endregion
    }
}