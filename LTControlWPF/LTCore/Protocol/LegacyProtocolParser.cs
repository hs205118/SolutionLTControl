using LTCore.Model;

namespace LTCore.Protocol
{
    /// <summary>
    /// 旧版解析：必须命中 devconfig 中的设备与单位配置。
    /// </summary>
    internal static class LegacyProtocolParser
    {
        internal static int TryParse(
            List<byte> liInputData,
            ModelDeviceConfig? curDeviceConfig,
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

            if (curDeviceConfig?.ListDevices == null || curDeviceConfig.ListDevices.Count == 0)
            {
                log?.Invoke(portName + "：数据包解析设备配置为空");
                return protocolLength;
            }

            var index = 2;
            curResult.DeviceCode = liInputData[index++];
            curResult.UnitCode = liInputData[index++];

            var device = curDeviceConfig.ListDevices.Find(s => s.DeviceCode == curResult.DeviceCode);
            if (device == null)
            {
                log?.Invoke(portName + "：数据包解析没有配置0x" + curResult.DeviceCode.ToString("X2") + "设备名称");
                return protocolLength;
            }

            var unit = device.ListUnit?.Find(s => s.UnitCode == curResult.UnitCode);
            if (unit == null)
            {
                log?.Invoke(portName + "：数据包解析没有配置‘" + device.DeviceName + "’的"
                    + curResult.UnitCode.ToString("X2") + "设备单位");
                return protocolLength;
            }

            curResult.DeviceName = device.DeviceName;
            curResult.UnitName = unit.UnitName;
            curResult.Material = unit.Material;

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
