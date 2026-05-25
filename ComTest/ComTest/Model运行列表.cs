using System;
using System.Collections.Generic;
using System.IO.Ports;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace ComTest
{
    internal class Model运行列表
    {
        public SerialPort SerialPort { get; set; } = null;
        public string 串口 { get; set; }
        public string 设备名称 { get; set; }
        public byte 设备码 { get; set; }
        public string 单位 { get; set; }
        public byte 单位码 { get; set; }
        public string 波特率 { get; set; }
        public double 最小值 { get; set; }
        public double 最大值 { get; set; }
    }
}
