using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class AppDto : BaseDto
    {
        /// <summary>
        /// 一个特殊的Id，对应客户端APP ID
        /// </summary>
        public string ClientAppId { get; set; }
        /// <summary>
        /// APP名字
        /// </summary>
        public string Name { get; set; }

        /// <summary>
        /// APP的最小版本号码
        /// </summary>
        public int AppMinVersion { get; set; }
    }
}
