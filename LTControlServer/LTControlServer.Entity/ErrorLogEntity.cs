// 修改时间：2026-03-30  修改原因：新增错误日志实体，用于接收客户端上传的错误日志文件
using LTControlServer.Entity.Base;
using System;

namespace LTControlServer.Entity
{
    /// <summary>
    /// 错误日志上传记录
    /// </summary>
    public class ErrorLogEntity : BaseEntity
    {
        /// <summary>
        /// 上传的文件名
        /// </summary>
        public string FileName { get; set; } = string.Empty;

        /// <summary>
        /// 服务器上存储的文件路径（相对路径）
        /// </summary>
        public string FilePath { get; set; } = string.Empty;

        /// <summary>
        /// 文件大小（字节）
        /// </summary>
        public long FileSize { get; set; }

        /// <summary>
        /// 用户备注
        /// </summary>
        public string Remark { get; set; } = string.Empty;

        /// <summary>
        /// 上传时间
        /// </summary>
        public DateTime UploadTime { get; set; }

        /// <summary>
        /// 是否已处理
        /// </summary>
        public bool IsProcessed { get; set; }

        /// <summary>
        /// 处理时间
        /// </summary>
        public DateTime? ProcessedTime { get; set; }

        /// <summary>
        /// 处理备注
        /// </summary>
        public string ProcessedRemark { get; set; } = string.Empty;

        public ErrorLogEntity()
        {
            UploadTime = DateTime.Now;
            IsProcessed = false;
        }
    }
}
