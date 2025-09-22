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
    public class LanguageController : AdmBaseController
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

        #region 文件上传
        public ActionResult Process(string id, string name, string type, 
            string lastModifiedDate, int size, 
            string desc,
            HttpPostedFileBase file)
        {
            try
            {
                string strLocalPath = Path.Combine(HttpRuntime.AppDomainAppPath,
                DirectoryConfiguration.UploadFileSaveDir);
                if (Request.Files.Count == 0)
                {
                    return Json(new { jsonrpc = 2.0, error = new { code = 102, message = "保存失败" }, id = "id" });
                }
                string strExtension = Path.GetExtension(file.FileName);
                string strNewSaveFileName = Guid.NewGuid().ToString("N") + strExtension;
                string strOrigFileNameNoExtension = file.FileName;
                if (!System.IO.Directory.Exists(strLocalPath))
                {
                    System.IO.Directory.CreateDirectory(strLocalPath);
                }
                string strSavePath = Path.Combine(strLocalPath, strNewSaveFileName);
                file.SaveAs(strSavePath);
                string strMd5 = GetMD5HashFromFile(strSavePath);
                /*
                //先判断数据库中对应文件名和md5存在
                int nUserId = CurrentUser.Id;
                Expression<Func<FileDto, bool>> exp = item => !item.IsDeleted;
                exp = exp.And(item => item.Md5 == strMd5);
                var model = fileService.GetOne(exp);
                if (model != null)
                {
                    //已经存在，则忽略这个保存
                    try
                    {
                        System.IO.File.Delete(strSavePath);
                    }
                    catch (Exception)
                    {

                    }
                    return Json(new { jsonrpc = 2.0, error = new { code = 102, message = "已存在相同文件不允许上传" }, id = "id" });
                }
                //不存在，则保存
                FileDto dto = new FileDto();
                dto.IsDeleted = false;
                dto.Md5 = strMd5;
                dto.Name = strOrigFileNameNoExtension;
                dto.Path = strNewSaveFileName;
                dto.Size = size;
                dto.UserId = CurrentUser.Id;
                fileService.Add(dto);
                */
                return Json(new
                {
                    jsonrpc = "2.0",
                    id = "id",
                    filePath = ""
                    //filePath = urlPath + "/" + filePathName
                });
            }
            catch(Exception)
            {
                return Json(new { jsonrpc = 2.0, error = new { code = 102, message = "保存图片出现异常" }, id = "id" });
            }
            
        }

        private string GetMD5HashFromFile(string fileName)
        {
            try
            {
                FileStream file = new FileStream(fileName, FileMode.Open);
                System.Security.Cryptography.MD5 md5 = new System.Security.Cryptography.MD5CryptoServiceProvider();
                byte[] retVal = md5.ComputeHash(file);
                file.Close();

                StringBuilder sb = new StringBuilder();
                for (int i = 0; i < retVal.Length; i++)
                {
                    sb.Append(retVal[i].ToString("x2"));
                }
                return sb.ToString();
            }
            catch (Exception ex)
            {
                throw new Exception("GetMD5HashFromFile() fail,error:" + ex.Message);
            }
        }
        #endregion

        #region 文件下载
        public ActionResult Download(string path,string name)
        {
            try
            {
                string strLocalDir = Path.Combine(HttpRuntime.AppDomainAppPath,
                DirectoryConfiguration.UploadFileSaveDir);
                string strDownloadFilePath = strLocalDir + "\\" + path;//路径
                //先判断文件是否存在
                if (!System.IO.File.Exists(strDownloadFilePath))
                {
                    throw new Exception("下载失败：\r\n您要下载的图片不存在");
                }
                //string strExtension = Path.GetExtension(path);
                //文件不存在
                return File(strDownloadFilePath, "text/plain", name);
            }
            catch(Exception ex)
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
        #endregion
    }
}