namespace LTCore.SerialListener
{
    internal interface ISerialPortMonitor
    {
        event EventHandler<string> PortInserted;
        event EventHandler<string> PortRemoved;

        void Start();
        void Stop();
    }
}
