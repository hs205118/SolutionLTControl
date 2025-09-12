using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    /// <summary>
    /// 
    /// </summary>
    public class PrintRecordInputDto:BaseInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public List<PrintRecordDetailInputDto> ListRecord {  get; set; }
    }

    /// <summary>
    /// 
    /// </summary>
    public class PrintRecordDetailInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string RecordDate { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public int PrintCount { get; set; } = 0;
        /// <summary>
        /// 
        /// </summary>
        public int PrintAddCount { get; set; } = 0;
    }


    /// <summary>
    /// 
    /// </summary>
    public class PrintRecordOutputDto : BaseOutputDto
    {

    }
}