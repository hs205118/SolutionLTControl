using LitJson;
using LTControlServer.Core.Extentions;
using LTControlServer.Entity;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Config;
using LTControlServer.Service.Dto;
using LTControlServer.WebApi.Core;
using LTControlServer.WebApi.Models;
using Newtonsoft.Json;
using Quartz.Collection;
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Linq.Expressions;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web;
using System.Web.Http;
using System.Web.Http.Results;
using System.Web.Security;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 小程序
    /// </summary>
    public class DataController : ApiBaseController
    {
        // 数据查询方法
        [HttpGet()]
        [Authorize]
        [Route("api/data/getdata")]
        public IHttpActionResult GetData()
        {
            // 模拟返回一组数据
            var data = new[]
            {
            new { id = 1, title = "数据项1", description = "这是第一个数据项的描述", createTime = DateTime.Now.AddDays(-5) },
            new { id = 2, title = "数据项2", description = "这是第二个数据项的描述", createTime = DateTime.Now.AddDays(-3) },
            new { id = 3, title = "数据项3", description = "这是第三个数据项的描述", createTime = DateTime.Now.AddDays(-1) },
            new { id = 4, title = "数据项4", description = "这是第四个数据项的描述", createTime = DateTime.Now },
        };

            return Ok(new
            {
                Success = true,
                Data = data,
                Total = data.Length
            });
        }
        /*
        // 文件上传方法
        [HttpPost()]
        [Authorize]
        [Route("api/data/upload")]
        public async Task<IHttpActionResult> UploadFile(IFormFile file)
        {
            if (file == null || file.Length == 0)
            {
                return Ok(new { Success = false, Message = "请选择要上传的文件" });
            }

            // 检查文件扩展名
            var extension = Path.GetExtension(file.FileName).ToLower();
            if (extension != ".zip")
            {
                return Ok(new { Success = false, Message = "只支持上传ZIP文件" });
            }

            try
            {
                // 创建上传目录
                var uploadPath = Path.Combine(Directory.GetCurrentDirectory(), "uploads");
                if (!Directory.Exists(uploadPath))
                {
                    Directory.CreateDirectory(uploadPath);
                }

                // 生成唯一文件名
                var fileName = $"{DateTime.Now:yyyyMMddHHmmss}_{file.FileName}";
                var filePath = Path.Combine(uploadPath, fileName);

                // 保存文件
                using (var stream = new FileStream(filePath, FileMode.Create))
                {
                    await file.CopyToAsync(stream);
                }

                return Ok(new
                {
                    Success = true,
                    Message = "文件上传成功",
                    FileName = fileName,
                    FileSize = file.Length
                });
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = "只支持上传ZIP文件" });
                //return Ok(500, new { Success = false, Message = $"上传失败: {ex.Message}" });
            }
        }

        // 文件下载方法
        [HttpGet()]
        [Authorize]
        [Route("api/data/download")]
        public IHttpActionResult DownloadFile()
        {
            try
            {
                // 这里模拟创建一个同步数据文件
                var downloadPath = Path.Combine(Directory.GetCurrentDirectory(), "downloads");
                if (!Directory.Exists(downloadPath))
                {
                    Directory.CreateDirectory(downloadPath);
                }

                var fileName = "sync_data.zip";
                var filePath = Path.Combine(downloadPath, fileName);

                // 如果文件不存在，创建一个示例文件
                if (!System.IO.File.Exists(filePath))
                {
                    // 这里应该生成实际的同步数据文件
                    // 现在只是创建一个示例文件
                    System.IO.File.WriteAllText(filePath, "示例同步数据内容");
                }

                var fileBytes = System.IO.File.ReadAllBytes(filePath);
                return File(fileBytes, "application/zip", fileName);
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = "只支持上传ZIP文件" });
                //return StatusCode(500, new { Success = false, Message = $"下载失败: {ex.Message}" });
            }
        }
        */
    }
}
