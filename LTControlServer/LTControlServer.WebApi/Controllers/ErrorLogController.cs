// Modify time: 2026-03-31  Reason: use MultipartMemoryStreamProvider to avoid missing temp file error
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using System;
using System.IO;
using System.Net.Http;
using System.Threading.Tasks;
using System.Web;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// Error log upload controller
    /// </summary>
    public class ErrorLogController : ApiController
    {
        public IErrorLogService errorLogService { get; set; }

        /// <summary>
        /// Client uploads error log file
        /// </summary>
        [HttpPost]
        [AllowAnonymous]
        [Route("api/errorLog/upload")]
        // Modify time: 2026-03-31  Reason: switch to MultipartMemoryStreamProvider to fix "file not found" upload error
        public async Task<IHttpActionResult> Upload()
        {
            try
            {
                if (!Request.Content.IsMimeMultipartContent())
                {
                    return Ok(new { Success = false, Message = "请使用multipart/form-data格式上传" });
                }

                // Capture HttpContext before first await
                string uploadDir = HttpContext.Current.Server.MapPath("~/App_Data/ErrorLogs");
                if (!Directory.Exists(uploadDir))
                {
                    Directory.CreateDirectory(uploadDir);
                }

                // Use in-memory stream provider to avoid temp file path issues
                var provider = new MultipartMemoryStreamProvider();
                await Request.Content.ReadAsMultipartAsync(provider);

                HttpContent fileContent = null;
                string remark = "";
                string originalFileName = "";

                foreach (var content in provider.Contents)
                {
                    var disposition = content.Headers.ContentDisposition;
                    string fieldName = disposition?.Name?.Trim('"') ?? "";
                    if (disposition != null && disposition.FileName != null)
                    {
                        fileContent = content;
                    }
                    else if (fieldName == "remark")
                    {
                        remark = await content.ReadAsStringAsync();
                    }
                    else if (fieldName == "fileName")
                    {
                        originalFileName = await content.ReadAsStringAsync();
                    }
                }

                if (fileContent == null)
                {
                    return Ok(new { Success = false, Message = "未找到上传文件" });
                }

                byte[] fileBytes = await fileContent.ReadAsByteArrayAsync();

                if (string.IsNullOrEmpty(originalFileName))
                {
                    originalFileName = fileContent.Headers.ContentDisposition?.FileName?.Trim('"') ?? "log.txt";
                }

                // Generate safe storage file name
                string safeFileName = DateTime.Now.ToString("yyyyMMdd_HHmmss") + "_" + Guid.NewGuid().ToString("N").Substring(0, 8) + ".txt";
                string destPath = Path.Combine(uploadDir, safeFileName);

                // Write bytes directly, no temp file to move
                File.WriteAllBytes(destPath, fileBytes);

                // Save record to database
                var dto = new ErrorLogDto
                {
                    FileName = originalFileName,
                    FilePath = safeFileName,
                    FileSize = fileBytes.Length,
                    Remark = remark ?? "",
                    UploadTime = DateTime.Now,
                    IsProcessed = false,
                    IsDeleted = false
                };

                bool success = errorLogService.Add(dto);
                if (!success)
                {
                    return Ok(new { Success = false, Message = "保存记录失败" });
                }

                return Ok(new { Success = true, Message = "上传成功" });
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = "上传失败: " + ex.Message });
            }
        }
    }
}