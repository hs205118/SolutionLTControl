using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Web;
using System.Web.Mvc;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    public class WebUploadController : Controller
    {
        public JsonResult FileMD5Check(int type, string fileName, string fileMd5, long fileSize)
        {
            var res = new { FileResult = false};
            return Json(res, JsonRequestBehavior.AllowGet);
        }

        public JsonResult BlockMD5Check(int type, string fileName, string fileMd5, long fileSize)
        {
            var res = new { BlockResult = false };
            return Json(res, JsonRequestBehavior.AllowGet);
        }












        static string localPath = string.Empty;
        static string Dir = string.Empty;
        private static string chunksTempPath = "ChunksTemp";
        public WebUploadController()
        {

            Dir = "/Upload/" + DateTime.Now.ToString("yyyy") + "/" + DateTime.Now.ToString("yyyy-MM") + "/" + DateTime.Now.ToString("yyyy-MM-dd") + "/";
            localPath = HttpRuntime.AppDomainAppPath + Dir;
            if (!Directory.Exists(localPath))
            {
                Directory.CreateDirectory(localPath);
            }
            if (!localPath.EndsWith("/") && !localPath.EndsWith("\\"))
            {
                localPath = localPath + "/";
            }
        }
        // GET: WebUpload
        public ActionResult Index()
        {
            return View();
        }

        [HttpPost]
        public JsonResult MD5Check(int type, string fileName, string fileMd5, long fileSize)
        {
            var res = new { rtn = 0,msg="", obj=0 };
            return Json(res, JsonRequestBehavior.AllowGet);

            //Integer type = md5FileVO.getType();
            //Long chunk = md5FileVO.getChunk();
            //String fileName = md5FileVO.getFileName();
            //Long fileSize = md5FileVO.getFileSize();
            //if (type == 0)
            //{// 未分片校验 
            //    String destfilePath = UPLOAD_PATH + File.separator + fileName;
            //    File destFile = new File(destfilePath);
            //    if (destFile.exists() && destFile.length() == fileSize)
            //    {
            //        return RETURN.success("文件已存在，跳过", 1);
            //    }
            //    else
            //    {
            //        return RETURN.success("文件不存在", 0);
            //    }
            //}
            //else
            //{// 分片校验 
            //    String fileMd5 = md5FileVO.getFileMd5();
            //    String destFileDir = UPLOAD_PATH + File.separator + fileMd5;
            //    String destFileName = chunk + Delimiter + fileName;
            //    String destFilePath = destFileDir + File.separator + destFileName;
            //    File destFile = new File(destFilePath);
            //    if (destFile.exists() && destFile.length() == fileSize)
            //    {
            //        return RETURN.success("分片已存在，跳过", 1);
            //    }
            //    else
            //    {
            //        return RETURN.success("分片不存在", 0);
            //    }
            //}
        }

        /// <summary>
        /// 多文件分片上传
        /// </summary>
        /// <param name="file"></param>
        /// <returns></return
        [HttpPost]
        public ActionResult UploadFile()
        {
            FileResources file = new FileResources();
            file.file = Request.Files["file"];//表单中取得分块文件;
            file.id = Request["id"];
            file.name = Request["name"];
            file.size = Convert.ToInt64(Request["size"]);
            file.type = Request["type"];
            file.chunks = Convert.ToInt64(Request["chunks"]);
            file.chunk = Convert.ToInt64(Request["chunk"]);

            if (Request.Files.Count == 0)
            {
                return Json(new { jsonrpc = 2.0, error = new { code = 102, message = "保存失败" }, id = "id" });
            }
            //上传
            if (file.chunks == 0)
            {
                var FilePath = SaveTempFile(file);
                return Json(new
                {
                    jsonrpc = "2.0",
                    id = file.id,
                    filePath = FilePath,
                    filename = file.name

                });
            }
            //分片上传
            else
            {
                var result = ProcessChunks(file);
                if (result.Item1)
                {
                    return Json(new
                    {
                        rtn = 0,
                        msg = "",
                        obj = 1
                    });
                }
                else
                {
                    return Json(new
                    {
                        rtn = 1,
                        msg = "",
                        obj = 1
                    });
                }
            }
        }
        /// <summary>
        /// 上传图片
        /// </summary>
        /// <param name="FileDto"></param>
        /// <returns></returns>  

        public ActionResult UploadImg(FileResources fileImg)
        {
            string filePathName = string.Empty;

            if (Request.Files.Count == 0)
            {
                return Json(new { jsonrpc = 2.0, error = new { code = 102, message = "保存失败" }, id = "id" });
            }
            string ex = Path.GetExtension(fileImg.file.FileName);
            filePathName = Guid.NewGuid().ToString("N") + ex;
            if (!System.IO.Directory.Exists(localPath))
            {
                System.IO.Directory.CreateDirectory(localPath);
            }
            fileImg.file.SaveAs(Path.Combine(localPath, filePathName));
            //压缩图片

            GetPicThumbnail(Path.Combine(localPath, filePathName), Path.Combine(localPath, "Compress_" + filePathName), 300, 300, 100);
            return Json(new
            {
                jsonrpc = "2.0",
                id = fileImg.id,
                filePath = Dir + filePathName,
                CompressPath = Dir + "Compress_" + filePathName
            });
        }
        /// <summary>
        /// 保存单个文件
        /// </summary>
        /// <param name="file"></param>
        /// <returns></returns>
        protected string SaveTempFile(FileResources file)
        {
            //保存临时文件
            var ext = Path.GetExtension(file.file.FileName);
            var filePathName = Guid.NewGuid().ToString("N") + ext;
            if (!System.IO.Directory.Exists(localPath + Dir))
            {
                System.IO.Directory.CreateDirectory(localPath + Dir);
            }
            using (FileStream fs = new FileStream(localPath + Dir + filePathName, FileMode.Create, FileAccess.Write, FileShare.ReadWrite))
            {
                file.file.InputStream.CopyTo(fs);
                fs.Flush();
                fs.Close();
            }
            return localPath + Dir + filePathName;
        }
        /// <summary>
        /// 分片保存文件
        /// </summary>
        /// <param name="attachFileDto"></param>
        /// <returns></returns>
        protected Tuple<bool, string, string> ProcessChunks(FileResources attachFileDto)
        {
            //唯一键 前台组件guid 加前台 文件id 

            //先保存分片文件
            var tempPath = Path.Combine(localPath, chunksTempPath);
            if (!System.IO.Directory.Exists(tempPath))
            {
                System.IO.Directory.CreateDirectory(tempPath);
            }
            using (FileStream fs = new FileStream(Path.Combine(tempPath, attachFileDto.chunk.ToString()), FileMode.Create, FileAccess.Write, FileShare.ReadWrite))
            {
                attachFileDto.file.InputStream.CopyTo(fs);
                fs.Flush();
                fs.Close();
            }
            //已完成时 合并分片        //验证文件数量 及总文件大小 多线程可能会同时进入下面代码
            if (System.IO.Directory.Exists(tempPath) && (long)System.IO.Directory.GetFiles(tempPath).Count() == attachFileDto.chunks && new DirectoryInfo(tempPath).GetFiles().Sum(file => file.Length) == attachFileDto.size)
            {
                var files = System.IO.Directory.GetFiles(tempPath);
                var listFile = files.OrderBy(x => x.Length).ThenBy(x => x).ToList();
                var ext = Path.GetExtension(attachFileDto.file.FileName);
                var filePathName = Guid.NewGuid().ToString("N") + ext;
                using (FileStream fs = new FileStream(localPath + filePathName, FileMode.Create, FileAccess.Write, FileShare.None))
                {
                    if (!System.IO.Directory.Exists(tempPath) || (long)System.IO.Directory.GetFiles(tempPath).Count() != attachFileDto.chunks || new DirectoryInfo(tempPath).GetFiles().Sum(file => file.Length) != attachFileDto.size)
                    {
                        return new Tuple<bool, string, string>(false, "", "");
                    }
                    listFile.ForEach(it =>
                    {
                        var bytes = System.IO.File.ReadAllBytes(it);
                        fs.Write(bytes, 0, bytes.Length);
                        System.IO.File.Delete(it);
                    });
                    fs.Flush();
                    fs.Close();
                    System.IO.Directory.Delete(tempPath, true);
                }
                return new Tuple<bool, string, string>(true, Dir + filePathName, attachFileDto.name);
            }
            return new Tuple<bool, string, string>(false, "", "");
        }
        /// <summary>
        /// 根据指定尺寸得到按比例缩放的尺寸,返回true表示以更改尺寸
        /// </summary>
        /// <param name="picWidth">图片宽度</param>
        /// <param name="picHeight">图片高度</param>
        /// <param name="specifiedWidth">指定宽度</param>
        /// /// <param name="specifiedHeight">指定高度</param>
        /// <returns>返回true表示以更改尺寸</returns>
        private bool GetPicZoomSize(ref int picWidth, ref int picHeight, int specifiedWidth, int specifiedHeight)
        {
            int sW = 0, sH = 0;
            Boolean isZoomSize = false;
            //按比例缩放
            Size tem_size = new Size(picWidth, picHeight);
            if (tem_size.Width > specifiedWidth || tem_size.Height > specifiedHeight) //将**改成c#中的或者操作符号
            {
                if ((tem_size.Width * specifiedHeight) > (tem_size.Height * specifiedWidth))
                {
                    sW = specifiedWidth;
                    sH = (specifiedWidth * tem_size.Height) / tem_size.Width;
                }
                else
                {
                    sH = specifiedHeight;
                    sW = (tem_size.Width * specifiedHeight) / tem_size.Height;
                }
                isZoomSize = true;
            }
            else
            {
                sW = tem_size.Width;
                sH = tem_size.Height;
            }
            picHeight = sH;
            picWidth = sW;
            return isZoomSize;
        }
        /// <summary>
        /// 无损压缩图片
        /// </summary>
        /// <param name="sFile">原图片</param>
        /// <param name="dFile">压缩后保存位置</param>
        /// <param name="dHeight">高度</param>
        /// <param name="dWidth">宽度</param>
        /// <param name="flag">压缩质量 1-100</param>
        /// <returns></returns>

        public bool GetPicThumbnail(string sFile, string dFile, int dHeight, int dWidth, int flag)
        {
            System.Drawing.Image iSource = System.Drawing.Image.FromFile(sFile);
            ImageFormat tFormat = iSource.RawFormat;
            int sW = iSource.Width, sH = iSource.Height;

            GetPicZoomSize(ref sW, ref sH, dWidth, dHeight);

            Bitmap ob = new Bitmap(dWidth, dHeight);
            Graphics g = Graphics.FromImage(ob);
            g.Clear(Color.WhiteSmoke);
            g.CompositingQuality = CompositingQuality.HighQuality;
            g.SmoothingMode = SmoothingMode.HighQuality;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.DrawImage(iSource, new Rectangle((dWidth - sW) / 2, (dHeight - sH) / 2, sW, sH), 0, 0, iSource.Width, iSource.Height, GraphicsUnit.Pixel);
            g.Dispose();
            //以下代码为保存图片时，设置压缩质量
            EncoderParameters ep = new EncoderParameters();
            long[] qy = new long[1];
            qy[0] = flag;//设置压缩的比例1-100
            EncoderParameter eParam = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, qy);
            ep.Param[0] = eParam;
            try
            {
                ImageCodecInfo[] arrayICI = ImageCodecInfo.GetImageEncoders();

                ImageCodecInfo jpegICIinfo = null;

                for (int x = 0; x < arrayICI.Length; x++)
                {
                    if (arrayICI[x].FormatDescription.Equals("JPEG"))
                    {
                        jpegICIinfo = arrayICI[x];
                        break;
                    }
                }
                if (jpegICIinfo != null)
                {
                    ob.Save(dFile, jpegICIinfo, ep);//dFile是压缩后的新路径
                }
                else
                {
                    ob.Save(dFile, tFormat);
                }
                return true;
            }
            catch
            {
                return false;
            }
            finally
            {
                iSource.Dispose();
                ob.Dispose();
            }
        }
    }


    public class FileResources
    {

        public string id { get; set; }
        public string name { get; set; }
        public string type { get; set; }

        public HttpPostedFileBase file { get; set; }
        public string lastModifiedDate { get; set; }
        public long size { get; set; }

        public long? chunks { get; set; }
        public long? chunk { get; set; }
    }
}