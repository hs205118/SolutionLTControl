using System.IO.Ports;

namespace LTCore.SerialListener
{
    internal abstract class SerialPortMonitorBase :CoreBase, ISerialPortMonitor
    {
        public abstract event EventHandler<string> PortInserted;
        public abstract event EventHandler<string> PortRemoved;

        protected string[] _previousPorts = new string[] { };

        public SerialPortMonitorBase(Action<EnumMessageType, string> actionLog)
            :base(actionLog)
        {

        }

        public abstract void Start();

        public abstract void Stop();


        protected void InitPort(EventHandler<string> portInserted)
        {
            var currentPorts = SerialPort.GetPortNames();

            // 查找插入的串口
            foreach (var port in currentPorts.Except(_previousPorts))
            {
                portInserted?.Invoke(this, port);
            }

            _previousPorts = currentPorts;
        }
    }
}
