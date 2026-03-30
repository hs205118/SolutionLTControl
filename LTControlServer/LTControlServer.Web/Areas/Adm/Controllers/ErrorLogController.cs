// 修改时间：2026-03-30  修改原因：新增错误日志管理控制器，用于管理员查看、下载和标记处理客户端上传的错误日志
using LTControlServer.Core.Extentions;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Linq.Expressions;
using System.Web;
using System.Web.Mvc;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    public class ErrorLogController : AdmBaseController
    {
        public IErrorLogService errorLogService { get; set; }

        // GET: Adm/ErrorLog
        public ActionResult Index(int moudleId, int menuId, int btnId)
        {
            GetButtons(menuId);
            return View();
        }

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

            // 修改时间：2026-03-30  修改原因：支持按处理状态过滤
            string filterStatus = Request["filterStatus"];

            Expression<Func<ErrorLogDto, bool>> exp = item => !item.IsDeleted;

            if (!string.IsNullOrEmpty(filterStatus))
            {
                if (filterStatus == "processed")
                {
                    exp = exp.And(item => item.IsProcessed);
                }
                else if (filterStatus == "unprocessed")
                {
                    exp = exp.And(item => !item.IsProcessed);
                }
            }

            if (!queryBase.SearchKey.IsBlank())
            {
                exp = exp.And(item => item.FileName.Contains(queryBase.SearchKey)
                    || item.Remark.Contains(queryBase.SearchKey));
            }

            var dto = errorLogService.GetWithPages(queryBase, exp, Request["orderBy"] ?? "UploadTime", Request["orderDir"] ?? "desc");
            var res = new ResultDto<ErrorLogDto>
            {
                start = dto.start,
                length = dto.length,
                recordsTotal = dto.recordsTotal,
                data = dto.data.Select(d => new ErrorLogDto
                {
                    Id = d.Id,
                    UId = d.UId,
                    FileName = d.FileName,
                    FilePath = d.FilePath,
                    FileSize = d.FileSize,
                    Remark = d.Remark,
                    UploadTime = d.UploadTime,
                    IsProcessed = d.IsProcessed,
                    ProcessedTime = d.ProcessedTime,
                    ProcessedRemark = d.ProcessedRemark,
                    CreateDateTime = d.CreateDateTime
                }).ToList()
            };
            return Json(res, JsonRequestBehavior.AllowGet);
        }

        /// <summary>
        /// 下载错误日志文件
        /// </summary>
        [HttpGet]
        public ActionResult Download(int id)
        {
            try
            {
                var model = errorLogService.GetOne(item => item.Id == id && !item.IsDeleted);
                if (model == null)
                {
                    return HttpNotFound("文件记录不存在");
                }

                string uploadDir = Server.MapPath("~/App_Data/ErrorLogs");

                // 注意：WebApi上传到WebApi的App_Data目录，需要确认文件位置
                // 如果WebApi和Web共享同一个目录，直接使用
                // 否则需要配置公共路径
                string filePath = Path.Combine(uploadDir, model.FilePath);

                // 也尝试在WebApi项目的App_Data中查找
                if (!System.IO.File.Exists(filePath))
                {
                    // 尝试从配置或约定路径查找
                    string webApiDataDir = Server.MapPath("~/App_Data/ErrorLogs");
                    filePath = Path.Combine(webApiDataDir, model.FilePath);
                }

                if (!System.IO.File.Exists(filePath))
                {
                    return HttpNotFound("文件不存在");
                }

                // 修改时间：2026-03-31  修改原因：改用 FileContentResult (字节流) 确保 charset=utf-8 生效，防止 ASP.NET 自动追加 charset 参数导致乱码
                byte[] fileBytes = System.IO.File.ReadAllBytes(filePath);
                return File(fileBytes, "text/plain; charset=utf-8", model.FileName);
            }
            catch (Exception ex)
            {
                return HttpNotFound("下载失败: " + ex.Message);
            }
        }

        /// <summary>
        /// 标记为已处理
        /// </summary>
        [HttpPost]
        public JsonResult MarkProcessed(int id, string processedRemark)
        {
            try
            {
                var model = errorLogService.GetOne(item => item.Id == id && !item.IsDeleted);
                if (model == null)
                {
                    return Json(new { flag = false, msg = "记录不存在" });
                }

                model.IsProcessed = true;
                model.ProcessedTime = DateTime.Now;
                model.ProcessedRemark = processedRemark ?? "";

                bool success = errorLogService.Update(model);
                return Json(new { flag = success, msg = success ? "标记成功" : "标记失败" });
            }
            catch (Exception ex)
            {
                return Json(new { flag = false, msg = "操作失败: " + ex.Message });
            }
        }

        /// <summary>
        /// 标记为未处理
        /// </summary>
        [HttpPost]
        public JsonResult MarkUnprocessed(int id)
        {
            try
            {
                var model = errorLogService.GetOne(item => item.Id == id && !item.IsDeleted);
                if (model == null)
                {
                    return Json(new { flag = false, msg = "记录不存在" });
                }

                model.IsProcessed = false;
                model.ProcessedTime = null;
                model.ProcessedRemark = "";

                bool success = errorLogService.Update(model);
                return Json(new { flag = success, msg = success ? "取消标记成功" : "操作失败" });
            }
            catch (Exception ex)
            {
                return Json(new { flag = false, msg = "操作失败: " + ex.Message });
            }
        }

        /// <summary>
        /// 删除记录
        /// </summary>
        [HttpPost]
        public JsonResult Delete(string moudleId, string menuId, string btnId, List<int> ids)
        {
            var res = new Result<string>();

            if (ids != null && ids.Any())
                res.flag = errorLogService.DeleteBySetTag(item => ids.Contains(item.Id));

            return Json(res, JsonRequestBehavior.AllowGet);
        }

        #endregion
    }
}
