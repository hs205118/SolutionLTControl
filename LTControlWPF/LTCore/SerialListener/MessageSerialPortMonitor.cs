using System.Runtime.InteropServices;

namespace LTCore.SerialListener
{
    internal class MessageSerialPortMonitor: SerialPortMonitorBase
    {
        public override event EventHandler<string> PortInserted;
        public override event EventHandler<string> PortRemoved;

        // Windows API
        [DllImport("user32.dll", SetLastError = true)]
        public static extern IntPtr RegisterDeviceNotification(IntPtr hRecipient, IntPtr NotificationFilter, uint Flags);

        [DllImport("user32.dll", SetLastError = true)]
        public static extern bool UnregisterDeviceNotification(IntPtr Handle);

        private IntPtr _notificationHandle;

        public MessageSerialPortMonitor(Action<EnumMessageType, string> actionLog)
            : base(actionLog)
        {

        }

        public override void Start()
        {
            // 注册设备通知，这里使用串口设备的 GUID
            IntPtr notificationFilter = IntPtr.Zero; // 你可以使用 GUID 过滤器来精确匹配串口设备
            _notificationHandle = RegisterDeviceNotification(IntPtr.Zero, notificationFilter, 0);
        }

        public override void Stop()
        {
            if (_notificationHandle != IntPtr.Zero)
            {
                UnregisterDeviceNotification(_notificationHandle);
            }
        }
    }
}
