using LTCore.Model;
using System;
using System.Collections.Generic;
using System.Linq;

namespace LTCore.Protocol
{
    internal static class ProtocolParseHelper
    {
        // 修改时间：2026-06-24  修改原因：集中维护 LT 串口协议固定字节，避免 SerialPortManager 与新解析器各自硬编码。
        // 测试例子：合法帧应以 0x10,0x08 开头，最后 1 字节等于 index 1 到倒数第 2 字节的累加校验和。
        internal const byte FrameCallCode = 0x10;
        internal const byte FrameStartCode = 0x08;
        internal const byte ProtocolZeroDigit = 0x0A;

        internal static int GetByteValue(byte curByte)
        {
            if (curByte == ProtocolZeroDigit)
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
            if (liInputData[index++] != FrameCallCode)
            {
                log?.Invoke(portName + "：数据包解析呼叫码不对("
                    + "0x" + liInputData[index - 1].ToString("X2") + ")");
                consumed = 1;
                return false;
            }

            if (liInputData[index++] != FrameStartCode)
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
