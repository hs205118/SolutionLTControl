using LTControlServer.Entity.Base;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Entity
{
    /// <summary>
    /// APP的基本信息
    /// </summary>
    public class AppEntity : BaseEntity
    {
        /// <summary>
        /// 一个特殊的Id，对应客户端APP ID
        /// </summary>
        public string ClientAppId {  get; set; }
        /// <summary>
        /// APP名字
        /// </summary>
        public string Name {  get; set; }
		
		/// <summary>
        /// APP最小版本号
        /// </summary>
		public int AppMinVersion{  get; set; }
    }
}
