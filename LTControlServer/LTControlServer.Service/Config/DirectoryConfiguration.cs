using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Config
{
    public class DirectoryConfiguration
    {
        public static string UploadFileSaveDir { get { return "UploadFileSaveDir"; } }
        /// <summary>
        /// 文件分片传输时保存的临时文件
        /// </summary>
        public static string UploadFileSaveTempDir { get { return "UploadFileSaveTempDir"; } }
    }
}
