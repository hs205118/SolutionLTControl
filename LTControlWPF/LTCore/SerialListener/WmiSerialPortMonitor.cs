using System.IO.Ports;
using System.Management;

namespace LTCore.SerialListener
{
    internal class WmiSerialPortMonitor : SerialPortMonitorBase
    {
        private ManagementEventWatcher? _creationWatcher;
        private ManagementEventWatcher? _deletionWatcher;

        public override event EventHandler<string> PortInserted;
        public override event EventHandler<string> PortRemoved;

        public WmiSerialPortMonitor(Action<EnumMessageType, string> actionLog)
            : base(actionLog)
        {

        }
        public override void Start()
        {
            // 订阅设备插入事件
            var creationQuery = new WqlEventQuery("SELECT * FROM Win32_DeviceChangeEvent WHERE EventType = 2");
            _creationWatcher = new ManagementEventWatcher(creationQuery);
            _creationWatcher.EventArrived += OnPortInserted;
            _creationWatcher.Start();

            // 订阅设备移除事件
            var deletionQuery = new WqlEventQuery("SELECT * FROM Win32_DeviceChangeEvent WHERE EventType = 3");
            _deletionWatcher = new ManagementEventWatcher(deletionQuery);
            _deletionWatcher.EventArrived += OnPortRemoved;
            _deletionWatcher.Start();

            //默认所有
            //不然拔出的时候不会触发
            _previousPorts = SerialPort.GetPortNames();
        }

        public override void Stop()
        {
            // 停止监听事件
            _creationWatcher?.Stop();
            _deletionWatcher?.Stop();
        }

        private void OnPortInserted(object sender, EventArrivedEventArgs e)
        {
            var currentPorts = SerialPort.GetPortNames();

            // 查找插入的串口
            foreach (var port in currentPorts.Except(_previousPorts))
            {
                PortInserted?.Invoke(this, port);
            }
            _previousPorts = currentPorts;
        }

        private void OnPortRemoved(object sender, EventArrivedEventArgs e)
        {
            var currentPorts = SerialPort.GetPortNames();

            foreach (var port in _previousPorts.Except(currentPorts))
            {
                PortRemoved?.Invoke(this, port);
            }
            _previousPorts = currentPorts;
        }
    }
}
