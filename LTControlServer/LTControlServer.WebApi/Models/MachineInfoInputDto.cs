using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class MachineInfoInputDto: BaseInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string CPU {  get; set; }
        /// <summary>
        /// 
        /// </summary>
        public string MACAddress { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public string BiosSerial { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public string BoardSerial { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public string DiskSerial { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public string UUID { get; set; }
    }
}