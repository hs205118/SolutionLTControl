namespace LTCore.Model
{
    public class ModelPortInsertRemovParam
    {
        /// <summary>
        /// 用来管理是否是同一个设备
        /// </summary>
        public string DeviceId { get; set; } = "";

        /// <summary>
        /// 是否是插入事件
        /// </summary>
        public bool IsInsert {  get; set; }

        /// <summary>
        /// 如果插入是code改变导致，则为true
        /// </summary>
        public bool IsCodeChange { get; set; } = false;

        /// <summary>
        /// Com口名字
        /// </summary>
        public string PortName {  get; set; }

        /// <summary>
        /// 对应的命名
        /// </summary>
        public string DeviceName {  get; set; }

        /// <summary>
        /// 设备码
        /// </summary>
        public byte DeviceCode {  get; set; }
    }
}
