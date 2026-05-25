using System.IO.Ports;
using System.Timers;

namespace LTCore.SerialListener
{
    internal class PollingSerialPortMonitor : SerialPortMonitorBase
    {
        private System.Timers.Timer? _timer;
        private string[] _previousPorts = Array.Empty<string>();

        public override event EventHandler<string>? PortInserted;
        public override event EventHandler<string>? PortRemoved;

        private object _lock = new object();
        public PollingSerialPortMonitor(Action<EnumMessageType, string> actionLog)
            : base(actionLog)
        {
        }

        public override void Start()
        {
            _previousPorts = SerialPort.GetPortNames();
            _timer = new System.Timers.Timer(500); // 每秒轮询
            _timer.Elapsed += OnTimerElapsed;
            _timer.AutoReset = true;
            _timer.Start();

            //_log(EnumMessageType.Info, "串口监控已启动（基于轮询）");
        }

        public override void Stop()
        {
            _timer?.Stop();
            _timer?.Dispose();
            _timer = null;

            //_log(EnumMessageType.Info, "串口监控已停止");
        }

        private void OnTimerElapsed(object? sender, ElapsedEventArgs e)
        {
            lock(_lock)
            {
                var currentPorts = SerialPort.GetPortNames();

                var inserted = currentPorts.Except(_previousPorts);
                var removed = _previousPorts.Except(currentPorts);

                foreach (var port in inserted)
                {
                    //_log(EnumMessageType.Info, $"检测到串口插入: {port}");
                    PortInserted?.Invoke(this, port);
                }

                foreach (var port in removed)
                {
                    //_log(EnumMessageType.Info, $"检测到串口移除: {port}");
                    PortRemoved?.Invoke(this, port);
                }

                _previousPorts = currentPorts;
            }
            
        }
    }
}
