using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class OfficialAccountQueryResponseDto
    {
        public int UserId { get; set; }
        public string UserName { get; set; }
        /// <summary>
        /// 是否启用大相片公众号
        /// </summary>
        public bool UseBigImage { get; set; } = false;
        /// <summary>
        /// 是否启用小相片公众号
        /// </summary>
        public bool UseSmallImage { get; set; } = false;

        /// <summary>
        /// 当天上传文件数量
        /// </summary>
        public int FileUploadCurDay { get; set; } = 0;
        /// <summary>
        /// 当月上传文件数量
        /// </summary>
        public int FileUploadCurMonth { get; set; } = 0;

        /// <summary>
        /// 当天上传文件数量
        /// </summary>
        public int FileDownloadCurDay { get; set; } = 0;
        /// <summary>
        /// 当月上传文件数量
        /// </summary>
        public int FileDownloadCurMonth { get; set; } = 0;

        /// <summary>
        /// 当天上传文件数量
        /// </summary>
        public int FocusRepeatCurDay { get; set; } = 0;
        /// <summary>
        /// 当月上传文件数量
        /// </summary>
        public int FocusRepeatCurMonth { get; set; } = 0;

        public int FocusNoRepeatCurDay { get; set; } = 0;
        /// <summary>
        /// 当月上传文件数量
        /// </summary>
        public int FocusNoRepeatCurMonth { get; set; } = 0;
    }
}
