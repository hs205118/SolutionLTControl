using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{
    public class DevConfigModel : BaseModel
    {

        private string _DevName = "设备";
        private string _DevName2 = "Devic";
        private byte _Code = 0;
        private bool _EnableMaxAlarm = false;
        private double _MaxValue;
        private string _MaxAlarmColor = "#FF0000";
        private bool _EnableMinAlarm = false;
        private double _MinValue;
        private string _MinAlarmColor = "#FF0000";
        private bool _IgMaxEanble = false;
        private bool _IgMinEanble = false;
        private double _IgMaxValue;
        private double _IgMinValue;




        public string DevName { get => _DevName; set => SetProperty(ref _DevName, value); }

        public string DevName2 { get => _DevName2; set => SetProperty(ref _DevName2, value); }

        public byte Code { get => _Code; set => SetProperty(ref _Code, value); }


        public ObservableCollection<UnitModel> UnitLst { get; set; } = new ObservableCollection<UnitModel>();

        #region 报警设置

        public bool EnableMaxAlarm { get => _EnableMaxAlarm; set => SetProperty(ref _EnableMaxAlarm, value); }

        public double MaxValue { get => _MaxValue; set => SetProperty(ref _MaxValue, value); }

        public string MaxAlarmColor { get => _MaxAlarmColor; set => SetProperty(ref _MaxAlarmColor, value); }

        public bool EnableMinAlarm { get => _EnableMinAlarm; set => SetProperty(ref _EnableMinAlarm, value); }

        public double MinValue { get => _MinValue; set => SetProperty(ref _MinValue, value); }

        public string MinAlarmColor { get => _MinAlarmColor; set => SetProperty(ref _MinAlarmColor, value); }

        #endregion


        #region 忽略设置

        public bool IgMaxEanble { get => _IgMaxEanble; set => SetProperty(ref _IgMaxEanble, value); }

        public double IgMaxValue { get => _IgMaxValue; set => SetProperty(ref _IgMaxValue, value); }

        public bool IgMinEanble { get => _IgMinEanble; set => SetProperty(ref _IgMinEanble, value); }

        public double IgMinValue { get => _IgMinValue; set => SetProperty(ref _IgMinValue, value); }

        #endregion

        public LTCore.Model.ModelDeviceConfgDetail ToCoreDevModel()
        {
            return new LTCore.Model.ModelDeviceConfgDetail()
            {
                DeviceCode = Code,
                DeviceName = DevName,
                DevName2 = DevName2,
                ListUnit = UnitLst.Select(s => s.ToCoreUnitModel()).ToList()
            };
        }
    }

    public class UnitModel
    {
        public byte Code { get; set; }

        public string Name { get; set; }

        public string Name2 { get; set; }

        public string Material { get; set; }


        public string Material2 { get; set; }

        public UnitModel()
        {

        }

        public UnitModel(byte byteCode, string strName, string strName2, string strMaterial, string strMaterial2)
        {
            Code = byteCode;
            Name = strName;
            Name2 = strName2;
            Material = strMaterial;
            Material2 = strMaterial2;
        }

        public LTCore.Model.ModelDeviceUnitConfgDetail ToCoreUnitModel()
        {
            return new LTCore.Model.ModelDeviceUnitConfgDetail()
            {
                UnitCode = Code,
                UnitName = Name,
                Name2 = Name2,
                Material = Material,
                Material2 = Material2
            };
        }
    }
}
