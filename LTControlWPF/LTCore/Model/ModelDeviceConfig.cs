namespace LTCore.Model
{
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
    }
}
