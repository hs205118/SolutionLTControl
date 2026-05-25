using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace ComTest
{
    public class ModelStartParam
    {
        /// <summary>
        /// 最大管理的设备，如果是0，表示不限制
        /// </summary>
        //public int MaxDevice { get; set; } = 0;

        ///间隔多少推送一条数据（秒），中间的数据丢弃
        public int OnePacketTimeSecond { get; set; } = 10;

        public ModelDeviceConfg DeviceConfg { get; set; }

        public ModelStartParam()
        {
        }
    }
    public class ModelDeviceConfg
    {
        public List<int> BaudrateArry { get; set; }
        public List<ModelDeviceConfgDetail> ListDevices { get; set; } = new List<ModelDeviceConfgDetail>() { };
    }

    public class ModelDeviceConfig
    {
        public List<ModelDeviceConfgDetail> ListDevices { get; set; } = new List<ModelDeviceConfgDetail>() { };

        /// <summary>
        /// 尝试波特率
        /// </summary>
        public List<int> BaudrateArry { get; set; }
    }

    public class ModelDeviceConfgDetail
    {
        public byte DeviceCode { get; set; } = 0x00;
        public string DeviceName { get; set; } = "";

        public List<ModelDeviceUnitConfgDetail> ListUnit { get; set; } = new List<ModelDeviceUnitConfgDetail>() { };
        public string DevName2 { get; set; }

        public string GetHexDeviceCode()
        {
            return "0x" + DeviceCode.ToString("X2");
        }
    }

    public class ModelDeviceUnitConfgDetail
    {
        /// <summary>
        /// 单位代码
        /// </summary>
        public byte UnitCode { get; set; } = 0x00;
        /// <summary>
        /// 单位名字
        /// </summary>
        public string UnitName { get; set; } = "";

        /// <summary>
        /// 材料，如钢，铝
        /// </summary>
        public string Material { get; set; } = "";
        public string Material2 { get; set; }
        public string Name2 { get; set; }

        public string GetHexUnitCode()
        {
            return "0x" + UnitCode.ToString("X2");
        }
    }

}
