namespace LTCore.Protocol
{
    /// <summary>
    /// 串口协议解析模式
    /// </summary>
    public enum SerialProtocolParseMode
    {
        /// <summary>
        /// 旧逻辑：必须命中 devconfig 中的设备/单位配置
        /// </summary>
        LegacyConfigLookup,

        /// <summary>
        /// 看板本地直连：仅校验协议格式，不依赖 devconfig
        /// </summary>
        DirectLenient
    }
}
