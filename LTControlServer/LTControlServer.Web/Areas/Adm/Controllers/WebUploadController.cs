using LTControlServer.Core.Extentions;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Config;
using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Linq.Expressions;
using System.Text;
using System.Web;
using System.Web.Mvc;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    public class WebUploadController : AdmBaseController
    {
        //public IFileService fileService { get; set; }

        #region 在文件上传之前，先检测这个文件是否存在
        /// <summary>
        /// 在文件上传之前，先检测这个文件是否存在
        /// </summary>
        /// <param name="type"></param>
        /// <param name="fileName"></param>
        /// <param name="fileMd5"></param>
        /// <param name="fileSize"></param>
        /// <returns></returns>
        [HttpPost]
        public JsonResult FileMD5Check(int type, string fileName, string fileMd5, long fileSize)
        {
            return Json(new { Success = true, FileExist = false, Message = "" }, JsonRequestBehavior.AllowGet);
            //try
            //{
            //    Expression<Func<FileDto, bool>> exp = item => !item.IsDeleted;
            //    exp = exp.And(item => item.Md5 == fileMd5);
            //    var model = fileService.GetOne(exp);
            //    if(model == null)
            //    {
            //        //文件不存在
            //        return Json(new { Success=true, FileExist=false,Message=""}, JsonRequestBehavior.AllowGet);
            //    }
            //    else
            //    {
            //        return Json(new { Success = true, FileExist = true, Message = "文件已存在" }, JsonRequestBehavior.AllowGet);
            //    }
            //}
            //catch(Exception)
            //{
            //    return Json(new { Success = false, FileExist = false, Message = "查询数据出现异常" }, JsonRequestBehavior.AllowGet);
            //}
        }
        #endregion

        #region 每一个分片上传之前先检测这个分片是否存在
        [HttpPost]
        public JsonResult BlockMD5Check(long chunk, int type, string fileName, string fileMd5, long fileSize)
        {
            try
            {
                string strTempFileDir = GetTempBlockFileSaveDir(fileMd5);
                var filesBlock = System.IO.Directory.GetFiles(strTempFileDir).ToList();
                for(int nIndex = 0; nIndex < filesBlock.Count; nIndex++)
                {
                    string strFileName = Path.GetFileName(filesBlock[nIndex]);
                    if(strFileName == chunk.ToString())
                    {
                        return Json(new { Success = true, BlockExist = true, Message = "" }, JsonRequestBehavior.AllowGet);
                    }
                }
                return Json(new { Success = true, BlockExist = false, Message = "" }, JsonRequestBehavior.AllowGet);
            }
            catch(Exception)
            {

            }
            return Json(new { Success = true, BlockExist = false, Message = "" }, JsonRequestBehavior.AllowGet);
        }
        #endregion

        private bool CheckMd5Exist(string strMd5)
        {
            return false;
            //Expression<Func<FileDto, bool>> exp = item => !item.IsDeleted;
            //exp = exp.And(item => item.Md5 == strMd5);
            //var model = fileService.GetOne(exp);
            //return (model != null);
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

        private string GetNewFileSavePath(string strUploadFileName)
        {
            try
            {
                //文件存储目录
                string strLocalPath = Path.Combine(HttpRuntime.AppDomainAppPath,
                DirectoryConfiguration.UploadFileSaveDir);

                string strExtension = Path.GetExtension(strUploadFileName);
                //文件新保存的文件名
                string strNewSaveFileName = Guid.NewGuid().ToString("N") + strExtension;
                if (!System.IO.Directory.Exists(strLocalPath))
                {
                    System.IO.Directory.CreateDirectory(strLocalPath);
                }
                //直接保存
                string strSavePath = Path.Combine(strLocalPath, strNewSaveFileName);
                return strSavePath;
            }
            catch (Exception)
            {
                throw new Exception("服务器获取保存文件路径出现异常");
            }
        }

        private string GetTempBlockFileSaveDir(string strFileMd5)
        {
            string strTempFileDir = Path.Combine(HttpRuntime.AppDomainAppPath,
                    DirectoryConfiguration.UploadFileSaveTempDir + "\\" + strFileMd5 + "\\");
            if (!System.IO.Directory.Exists(strTempFileDir))
            {
                System.IO.Directory.CreateDirectory(strTempFileDir);
            }
            return strTempFileDir;
        }

        /// <summary>
        /// 多文件分片上传
        /// </summary>
        /// <param name="file"></param>
        /// <returns></return
        [HttpPost]
        public ActionResult UploadFile()
        {
            try
            {
                #region 获取请求的参数
                HttpPostedFileBase file = Request.Files["file"];//表单中取得分块文件;
                string strName = Request["name"];
                string strType = Request["type"];
                long lSize = Convert.ToInt64(Request["size"]);
                long nChunks = Convert.ToInt64(Request["chunks"]);
                long nChunk = Convert.ToInt64(Request["chunk"]);
                string strMd5 = Request["fileMd5"];
                #endregion

                #region 校验参数
                if (Request.Files.Count == 0)
                {
                    return Json(new { jsonrpc = 2.0, error = new { code = 102, message = "保存失败" }, id = "id" });
                }
                #endregion

                #region 文件上传
                //上传
                string strSaveFilePath = "";
                if (nChunks == 0)
                {
                    //直接保存文件
                    strSaveFilePath = SaveNoBlockFile(strName, file);
                }
                //分片上传
                else
                {
                    //分片保存文件
                    var result = ProcessChunks(strMd5,file,nChunk,nChunks,lSize,strName);
                    if (result.Item1)
                    {
                        //所有分片已经保存
                        //运行到后面进行存储和验证
                        strSaveFilePath = result.Item2;
                    }
                    else
                    {
                        return Json(new { Success = true });
                    }
                }
                #endregion

                #region 上传与保存成功，后期处理
                //检测当前上传的文件是否有数据丢失
                string strLocalMd5 = GetMD5HashFromFile(strSaveFilePath);
                if(strLocalMd5 != strMd5)
                {
                    return Json(new { Success = false, Messsage = "上传的文件与前端计算的md5不同" });
                }
                return Json(new { Success = true, Message = "" });
                ////都通过了，则保存到数据库
                //var model = fileService.GetOne(item => item.Md5 == strLocalMd5);
                //if(model == null)
                //{
                //    //文件不存在，则新建添加
                //    FileDto dto = new FileDto();
                //    dto.IsDeleted = false;
                //    dto.Md5 = strMd5;
                //    dto.Name = strName;
                //    dto.Path = Path.GetFileName(strSaveFilePath).ToLower();
                //    dto.Size = (int)lSize;
                //    dto.UserId = CurrentUser.Id;
                //    bool bSuccess = fileService.Add(dto);
                //    if (bSuccess)
                //    {
                //        return Json(new { Success = true, Message = "" });
                //    }
                //    else
                //    {
                //        return Json(new { Success = false, Messsage = "文件上传成功，但是保存到数据库的时候失败！" });
                //    }
                //}
                //else 
                //{
                //    if(!model.IsDeleted)
                //    {
                //        //文件已经存在
                //        return Json(new { Success = false, Messsage = "文件已经存在" });
                //    }
                //    else
                //    {
                //        //文件以前上传过，但是被删除了
                //        model.IsDeleted = false;
                //        model.Name = strName;
                //        model.Path = Path.GetFileName(strSaveFilePath).ToLower();
                //        model.Size = (int)lSize;
                //        model.UserId = CurrentUser.Id;
                //        model.Md5 = strMd5;
                //        //文件以前上传过，但是被删除了，则直接更新最新信息
                //        bool bSuccess = fileService.Update(model);
                //        if (bSuccess)
                //        {
                //            return Json(new { Success = true, Message = "" });
                //        }
                //        else
                //        {
                //            return Json(new { Success = false, Messsage = "文件上传成功，但是更新到数据库的时候失败！" });
                //        }
                //    }

                //}
                #endregion

            }
            catch(Exception)
            {
                return Json(new { Success = false, Message = "上传文件出现异常" });
            }
        }

        

        protected string SaveNoBlockFile(string strUploadFileName, HttpPostedFileBase file)
        {
            try
            {
                //直接保存
                string strSavePath = GetNewFileSavePath(strUploadFileName);
                using (FileStream fs = new FileStream(strSavePath, 
                    FileMode.Create, FileAccess.Write, FileShare.ReadWrite))
                {
                    file.InputStream.CopyTo(fs);
                    fs.Flush();
                    fs.Close();
                }
                //保存后返回存储的路径
                return strSavePath;
            }
            catch(Exception)
            {
                throw new Exception("服务器保存文件出现异常");
            }
        }

        protected Tuple<bool, string> ProcessChunks(string strFileMd5, 
            HttpPostedFileBase file, long lChunk, 
            long lTotalChunks, long lFileTotalSize,
            string strUploadFileName)
        {
            try
            {
                //先保存分片文件
                string strTempFileDir = GetTempBlockFileSaveDir(strFileMd5);
                using (FileStream fs = new FileStream(Path.Combine(strTempFileDir, lChunk.ToString()),
                    FileMode.Create, FileAccess.Write, FileShare.ReadWrite))
                {
                    file.InputStream.CopyTo(fs);
                    fs.Flush();
                    fs.Close();
                }
                //已完成时 合并分片        
                //验证文件数量 及总文件大小 多线程可能会同时进入下面代码
                if (System.IO.Directory.Exists(strTempFileDir)
                    && (long)System.IO.Directory.GetFiles(strTempFileDir).Count() == lTotalChunks
                    && new DirectoryInfo(strTempFileDir).GetFiles().Sum(fileInfo => fileInfo.Length) == lFileTotalSize)
                {
                    string strNewSaveFilePath = GetNewFileSavePath(strUploadFileName);
                    var filesBlock = System.IO.Directory.GetFiles(strTempFileDir);
                    var listFileBlock = filesBlock.OrderBy(x => x.Length).ThenBy(x => x).ToList();
                    using (FileStream fs = new FileStream(strNewSaveFilePath,
                        FileMode.Create, FileAccess.Write,
                        FileShare.None))
                    {
                        listFileBlock.ForEach(it =>
                        {
                            var bytes = System.IO.File.ReadAllBytes(it);
                            fs.Write(bytes, 0, bytes.Length);
                            System.IO.File.Delete(it);
                        });
                        fs.Flush();
                        fs.Close();
                    }
                    try
                    {
                        //删除临时目录
                        System.IO.Directory.Delete(strTempFileDir, true);
                    }
                    catch (Exception)
                    {

                    }
                    return new Tuple<bool, string>(true, strNewSaveFilePath);
                }
                return new Tuple<bool, string>(false, "");
            }
            catch(Exception)
            {
                throw new Exception("保存分片文件失败");
            }
        }
    }
}