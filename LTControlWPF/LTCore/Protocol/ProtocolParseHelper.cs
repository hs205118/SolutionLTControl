using LTCore.Model;

namespace LTCore.Protocol
{
    internal static class ProtocolParseHelper
    {
        internal static int GetByteValue(byte curByte)
        {
            if (curByte == 0x0A)
            {
                return 0;
            }
            return curByte;
        }

        internal static bool TryValidateFrame(
            List<byte> liInputData,
            int protocolLength,
            string portName,
            Action<string>? log,
            out int consumed)
        {
            consumed = 0;
            if (liInputData.Count < protocolLength)
            {
                return false;
            }

            var index = 0;
            if (liInputData[index++] != 0x10)
            {
                log?.Invoke(portName + "：数据包解析呼叫码不对("
                    + "0x" + liInputData[index - 1].ToString("X2") + ")");
                consumed = 1;
                return false;
            }

            if (liInputData[index++] != 0x08)
            {
                log?.Invoke(portName + "：数据包解析开始码不对("
                    + "0x" + liInputData[index - 1].ToString("X2") + ")");
                consumed = 1;
                return false;
            }

            byte checksum = 0x00;
            for (int i = 1; i < protocolLength - 1; i++)
            {
                checksum += liInputData[i];
            }

            if (liInputData[protocolLength - 1] != checksum)
            {
                log?.Invoke(portName + "：数据包解析校验和不对");
                consumed = 1;
                return false;
            }

            consumed = protocolLength;
            return true;
        }

        internal static bool TryParseValue(
            List<byte> liInputData,
            ref int index,
            int protocolLength,
            Action<string>? log,
            out double value,
            out string showValue)
        {
            value = 0;
            showValue = "0";

            int nValue =
                GetByteValue(liInputData[index++]) * 10000
                + GetByteValue(liInputData[index++]) * 1000
                + GetByteValue(liInputData[index++]) * 100
                + GetByteValue(liInputData[index++]) * 10
                + GetByteValue(liInputData[index++]) * 1;

            int decimalFlag = liInputData[index++];
            if (decimalFlag > 9)
            {
                log?.Invoke("数据包解析小数点位不对：" + decimalFlag);
                return false;
            }

            int decimalPlaces = decimalFlag % 5;
            int sign = decimalPlaces > 4 ? -1 : 1;
            double divisor = Math.Pow(10, decimalPlaces);
            value = sign * (nValue / divisor);
            showValue = value.ToString("F" + decimalPlaces);
            return true;
        }

        internal static void FillRawPacket(List<byte> liInputData, int protocolLength, ModelNewDataParam result)
        {
            result.Data = liInputData.Take(protocolLength).ToArray();
        }
    }
}
