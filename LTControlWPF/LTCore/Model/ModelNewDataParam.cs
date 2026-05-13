namespace LTCore.Model
{
    public class ModelNewDataParam
    {
        public string Id {  get; set; } = Guid.NewGuid().ToString();

        /// <summary>
        /// 对应插拔事件中的Id
        /// </summary>
        public string DeviceId { get; set; } = "";

        public DateTime CreateTime { get; set; } = DateTime.Now;
        /// <summary>
        /// 收到的二进制数据
        /// 10 08 32 31 0A 0A 02 04 05 02 6C
        /// 0x10:   仪器呼叫码，固定
        /// 0x08:   开始码，固定
        /// 0x32:   仪器代码，此代码是推拉力计，通过读取配置文件读取
        /// 0x31:   拉力，单位Kgf，通过读取配置文件读取
        /// 0A 0A 02 04 05: 数据位，前面0A表示无效数据。2.45kgf
        /// 02，小数点位，两位小数点，负数
        /*
         3rd到 7th字节---- 5位数的测量值，数字 0-9h 表示 0-9 
                            0Ah-不显示，即该位数字不显示
        8th  字节---小数点位数 
         0 表示无小数点（即整数）
         1表示1位小数点(xxxx.x)
         2表示2位小数点(xxx.xx)
         3表示3位小数点(xx.xxx)
         4表示4位小数点(xxxx.x)
         5 表示负数, 1位小数点(-xxxx.x)
         6表示负数, 2位小数点(-xxx.xx)
        */
        /// 
        /// 6C: 校验和 (第2个字节08到倒数第二个字节02的累加和：08+32+31+0A+0A+02+04+05+02）
        /// </summary>
        public byte[] Data { get; set; }
        /// <summary>
        /// 对应的端口
        /// </summary>
        public string PortName { get; set; }

        /// <summary>
        /// 仪器代码
        /// </summary>
        public byte DeviceCode { get; set; }
        /// <summary>
        /// 仪器代码对应的名字
        /// </summary>
        public string DeviceName { get; set; }
        /// <summary>
        /// 单位代码
        /// </summary>
        public byte UnitCode { get; set; }
        /// <summary>
        /// 单位名字
        /// </summary>
        public string UnitName { get; set; }

        /// <summary>
        /// 单位的材质 铝 钢
        /// </summary>
        public string Material { get; set; } = "";

        /// <summary>
        /// 对应的值
        /// </summary>
        public double Value { get; set; }

        public string ShowValue { get; set; } = "0";


        /// <summary>
        /// 10个字节
        /// </summary>
        /// <returns></returns>
        internal int GetProtocolLen()
        {
            return 11;
        }

        private int GetByteValue(byte curByte)
        {
            if(curByte == 0x0A)
            {
                return 0;
            }
            return curByte;
        }
    }
}
