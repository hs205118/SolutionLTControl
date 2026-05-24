using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace ComTest
{
    internal interface ISerialPortMonitor
    {
        event EventHandler<string> PortInserted;
        event EventHandler<string> PortRemoved;

        void Start();
        void Stop();
    }
}
