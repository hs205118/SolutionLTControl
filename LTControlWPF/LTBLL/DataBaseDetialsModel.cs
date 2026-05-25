using LTCore.Model;
using Oracle.ManagedDataAccess.Types;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{
    public class DataBaseDetialsModel
    {
        public string? SeqId { get; set; }
        public string? CreateTime { get; set; }
        public string? PortName { get; set; }

        public string? DeviceName { get; set; }

        public string? DeviceCode { get; set; }

        public string? Value { get; set; }

        public string? Material { get; set; }

        public string? UnitName { get; set; }

        public string? UnitCode { get; set; }


        public static DataBaseDetialsModel ToDataBaseDetialsModel(ModelNewDataParam c)
        {

            return new DataBaseDetialsModel()
            {
                CreateTime = c.CreateTime.ToString("yyyy-MM-dd HH:mm:ss"),
                PortName = c.PortName,
                DeviceName = c.DeviceName,
                DeviceCode = "0x" + c.DeviceCode.ToString("X2"),
                Value = c.Value.ToString(),
                Material = c.Material,
                UnitName = c.UnitName,
                UnitCode = "0x" + c.UnitCode.ToString("X2")
            };
        }
    }
}
