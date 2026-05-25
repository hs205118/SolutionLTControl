using System;
using System.Collections.Generic;
using System.IO.Ports;
using System.Linq;
using System.Management;
using System.Text;
using System.Threading.Tasks;

namespace ComTest
{
    internal class WmiSerialPortMonitor : SerialPortMonitorBase
    {
        private ManagementEventWatcher _creationWatcher;
        private ManagementEventWatcher _deletionWatcher;

        public override event EventHandler<string> PortInserted;
        public override event EventHandler<string> PortRemoved;

        public override void Start()
        {
            InitPort(PortInserted);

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
        }

        private bool IsVirtualSerialPort(string portName)
        {
            // 通过 WMI 查询来判断是否是虚拟串口
            var query = new ManagementObjectSearcher($"SELECT * FROM Win32_SerialPort WHERE DeviceID = '{portName}'");

            foreach (ManagementObject port in query.Get())
            {
                string description = port["Description"]?.ToString();
                string driverName = port["DriverName"]?.ToString();

                // 根据设备描述或驱动程序名称判断虚拟串口
                if (description != null && description.Contains("Virtual"))
                {
                    return true; // 认为是虚拟串口
                }

                if (driverName != null && driverName.Contains("com0com"))
                {
                    return true; // 认为是虚拟串口
                }
            }

            return false; // 否则认为是物理串口
        }
    }
}
