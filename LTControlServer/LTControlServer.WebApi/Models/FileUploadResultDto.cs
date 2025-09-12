using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    public class FileUploadResultDto
    {
        /// <summary>
        /// 此次操作是否成功
        /// </summary>
        public bool Success { get; set; }
        /// <summary>
        /// 此次操作返回的消息提示
        /// </summary>
        public string Message { get; set; }

        /// <summary>
        /// 上传的文件都正确
        /// </summary>
        public bool FilesAllRight { get; set; }
        /// <summary>
        /// 上传的文件列表
        /// </summary>
        public List<FileUploadResultFileDto> Files = new List<FileUploadResultFileDto>();

        public FileUploadResultDto()
        {
            Success = true;
            Message = "";
            FilesAllRight = true;
        }
    }

    public class FileUploadResultFileDto
    {
        /// <summary>
        /// 此次文件是否上传成功
        /// </summary>
        public bool Success { get; set; }
        /// <summary>
        /// 用MD5标记的客户端的文件编号
        /// </summary>
        public string FileId { get; set; }
        /// <summary>
        /// 上传的文件的名字
        /// </summary>
        public string FileName { get; set; }
        /// <summary>
        /// 此次文件上传给出的提示信息
        /// </summary>
        public string Message { get; set; }

        public FileUploadResultFileDto()
        {
            Success = true;
            Message = "";
            FileId = "";
            FileName = "";
        }
    }
}