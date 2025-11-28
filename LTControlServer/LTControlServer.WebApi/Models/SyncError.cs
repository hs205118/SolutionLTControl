using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 同步错误
    /// </summary>
    public class SyncError
    {
        public string UId { get; set; }
        public string Message { get; set; }

        public string ErrorType { get; set; } // VersionConflict, PacketMismatch, Exception
    }
}