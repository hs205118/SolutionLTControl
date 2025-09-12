using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    public class ApplyDto: AccessBaseDto
    {
        /// <summary>
        /// 申请人账号
        /// </summary>
        public string UserCode {  get; set; }
        /// <summary>
        /// 申请人用户名
        /// </summary>
        public string UserName {  get; set; }
        /// <summary>
        /// 申请人密码
        /// </summary>
        public string UserPwd {  get; set; }
        /// <summary>
        /// 机器码1
        /// </summary>
        public string Code1 {  get; set; }
        /// <summary>
        /// 机器码2
        /// </summary>
        public string Code2 {  get; set; }
    }

    public class AccessBaseDto
    {
        /// <summary>
        /// 时间码
        /// </summary>
        public long TimeStamp {  get; set; }


    }


}