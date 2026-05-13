namespace LTCore.Model
{
    /// <summary>
    /// 管理插入的设备
    /// </summary>
    internal class ModelDevice
    {
        public string PortName {  get; set; }

        public string DeviceName { get; set; }

        public System.IO.Ports.SerialPort SerialPort { get; set; }

        /// <summary>
        /// 还没有处理的数据
        /// </summary>
        public List<byte> ListLeftData { get; set; } = new List<byte>();

        public bool 收到有效数据包 { get; set; } = false;

        public bool 应用初始化完成 { get; set; } = false;

        public List<ModelNewDataParam> ListCachePacket { get; set; } = new List<ModelNewDataParam>() { };
    }
}
