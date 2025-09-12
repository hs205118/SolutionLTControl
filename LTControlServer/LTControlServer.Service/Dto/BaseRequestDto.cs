using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class BaseRequestDto
    {
        /// <summary>
        /// 登录的账号
        /// </summary>
        public string AppId { get; set; }
        /// <summary>
        /// 一个md5值，具体计算方式： md5(AppId + md5(AppPwd) + TimeStamp.ToString())
        /// eg: md5(admin+md5(123456)+1623164849) = md5(admine10adc3949ba59abbe56e057f20f883e1623164849)
        /// = 7b9fda40c84046f5fd388cbec7ceab8d    注意，里面的+号忽略
        /// </summary>
        public string Token { get; set; }
        /// <summary>
        /// 当前系统的TimeStamp，考虑到可能本地电脑与服务器的时差较大，可以通过GetTimeStamp接口获取
        /// </summary>
        public long TimeStamp { get; set; }
    }
}
