// 修改时间：2026-03-30  修改原因：新增错误日志DTO
using System;

namespace LTControlServer.Service.Dto
{
    public class ErrorLogDto : BaseDto
    {
        public string FileName { get; set; } = string.Empty;
        public string FilePath { get; set; } = string.Empty;
        public long FileSize { get; set; }
        public string Remark { get; set; } = string.Empty;
        public DateTime UploadTime { get; set; }
        public bool IsProcessed { get; set; }
        public DateTime? ProcessedTime { get; set; }
        public string ProcessedRemark { get; set; } = string.Empty;
    }
}
