using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class RequestDataDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string Data {  get; set; }
    }

    /// <summary>
    /// 解密后实际的数据
    /// </summary>
    public class RequestDataSubDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string Action {  get; set; }
        /// <summary>
        /// 
        /// </summary>
        public string Data { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public long ServerTimeStamp { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public long ClientTimeStamp { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public string AppId { get; set; }

        /// <summary>
        /// APP版本号
        /// </summary>
        public int AppVersion { get; set; } = 0;
        /// <summary>
        /// 
        /// </summary>
        public string CPU { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string MACAddress { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string BiosSerial { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string BoardSerial { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string DiskSerial { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string UUID { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string Mark { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string UserCode { get; set; } = "";
    }
}