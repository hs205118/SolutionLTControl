using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    #region 注册
    /// <summary>
    /// 
    /// </summary>
    public class RegeisterInputDto:BaseInputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string UserCode {  get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string UserName { get; set; } = "";
        /// <summary>
        /// 
        /// </summary>
        public string UserPwd { get; set; } = "";

        /// <summary>
        /// 备注
        /// </summary>
        public string Mark { get; set; } = "";
    }
    #endregion

    #region 注册
    /// <summary>
    /// 
    /// </summary>
    public class RegeisterOutputDto : BaseOutputDto
    {
        /// <summary>
        /// 
        /// </summary>
        public string BaseData { get; set; }
    }
    #endregion
}