using LTCore.Model;

namespace LTCore.Protocol
{
    /// <summary>
    /// 看板本地直连专用解析：不依赖 devconfig，仅校验协议并输出原始设备/单位码。
    /// </summary>
    internal static class DirectProtocolParser
    {
        internal static int TryParse(
            List<byte> liInputData,
            ModelNewDataParam curResult,
            string portName,
            Action<string>? log,
            ref bool success)
        {
            success = false;
            var protocolLength = curResult.GetProtocolLen();

            if (!ProtocolParseHelper.TryValidateFrame(
                    liInputData, protocolLength, portName, log, out var consumed))
            {
                return consumed;
            }

            var index = 2;
            curResult.DeviceCode = liInputData[index++];
            curResult.UnitCode = liInputData[index++];

            curResult.DeviceName = "设备0x" + curResult.DeviceCode.ToString("X2");
            curResult.UnitName = "单位0x" + curResult.UnitCode.ToString("X2");
            curResult.Material = string.Empty;

            if (!ProtocolParseHelper.TryParseValue(liInputData, ref index, protocolLength, log,
                    out var value, out var showValue))
            {
                return protocolLength;
            }

            curResult.Value = value;
            curResult.ShowValue = showValue;
            curResult.CreateTime = DateTime.Now;
            ProtocolParseHelper.FillRawPacket(liInputData, protocolLength, curResult);

            success = true;
            return protocolLength;
        }
    }
}
