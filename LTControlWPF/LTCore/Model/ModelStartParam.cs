namespace LTCore.Model
{
    public class ModelStartParam
    {
        /// <summary>
        /// 最大管理的设备，如果是0，表示不限制
        /// </summary>
        //public int MaxDevice { get; set; } = 0;

        ///间隔多少推送一条数据（秒），中间的数据丢弃
        public int OnePacketTimeSecond { get; set; } = 10;

        public ModelDeviceConfig DeviceConfg { get; set; }

        public ModelStartParam()
        {
        }
    }
}
