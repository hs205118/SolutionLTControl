using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 上传请求
    /// </summary>
    public class SyncUploadRequest<T>
    {
        public string UserName { get; set; }
        public string DeviceId { get; set; }
        public List<T> Records { get; set; }
    }
}