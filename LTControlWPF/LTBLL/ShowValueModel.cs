using Microsoft.VisualBasic;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{
    public class ShowValueModel : BaseModel
    {
        private string _devid;
        private string _comName;
        private bool _isremoved;
        private string _devName = "";
        private string _material = "";
        private string _colorBrush = "#000000"; // Default color, can be changed based on value
        private string _currValue = "";
        private string _currUnit = "";
        private string _avgValue = "";
        private string _maxValue = "";
        private string _minValue = "";
        private int _count;


        private List<double> Values { get; set; } = new List<double>();


        public byte DevCode { get; set; }

        public string DevName
        {
            get => _devName;
            set => SetProperty(ref _devName, value);
        }

        public string DevId
        {
            get => _devid;
            set => SetProperty(ref _devid, value);
        }

        public string ComName
        {
            get => _comName;
            set => SetProperty(ref _comName, value);
        }

        public bool IsRemoved
        {
            get => _isremoved;
            set => SetProperty(ref _isremoved, value);
        }


        public string Material
        {
            get => _material;
            set => SetProperty(ref _material, value);
        }
        public string CurrValue
        {
            get => _currValue;
            set
            {
                SetProperty(ref _currValue, value);

                Values.Add(double.Parse(value));

                //获取当前后面保留几位小数
                int n小数点位数 = 0;
                {
                    int nPos = value.IndexOf('.');
                    if (nPos >= 0)
                    {
                        n小数点位数 = value.Length - nPos - 1;
                    }
                }

                AvgValue = Values.Average().ToString("F" + n小数点位数);
                MaxValue = Values.Max().ToString("F" + n小数点位数);
                MinValue = Values.Min().ToString("F" + n小数点位数);
                Count = Values.Count();
            }
        }
        public string ColorBrush
        {
            get => _colorBrush;
            set => SetProperty(ref _colorBrush, value);
        }
        public string CurrUnit
        {
            get => _currUnit;
            set => SetProperty(ref _currUnit, value);
        }

        public string AvgValue { get => _avgValue; set => SetProperty(ref _avgValue, value); }

        public string MaxValue { get => _maxValue; set => SetProperty(ref _maxValue, value); }

        public string MinValue { get => _minValue; set => SetProperty(ref _minValue, value); }

        public int Count { get => _count; set => SetProperty(ref _count, value); }
    }
}
