using LiveChartsCore;
using LiveChartsCore.Drawing;
using LiveChartsCore.SkiaSharpView;
using LiveChartsCore.SkiaSharpView.Painting;
using Newtonsoft.Json.Linq;
using SkiaSharp;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{
    public class ShowValueChartGroupItem : BaseModel
    {

        private string _DeviceName;

        public string DeviceId { get; set; }

        public string DeviceName
        {
            get => _DeviceName;
            set => SetProperty(ref _DeviceName, value);
        }

        /// <summary>
        /// 当前线条最大数量
        /// </summary>
        public int _LineMaxCurrentPointCount { get; set; } = 0;
        /// <summary>
        /// 最多页面显示多少个点
        /// </summary>
        public int _LineMaxShowPointCount { get; set; } = 40;

        public Axis[] VictoryXAxes { get; set; } =
        {
            new Axis
            {
                Labels=new List<string>(){ },
                LabelsRotation = 0,
                LabelsPaint=new SolidColorPaint(new SKColor(0, 0, 0))
                {
                    FontFamily="微软雅黑",
                },
                TextSize = 12,
                LabelsAlignment = Align.Middle,
                TicksPaint = new SolidColorPaint(new SKColor(35, 35, 35)),
                TicksAtCenter = true,
                MinStep = 1,
                ForceStepToMin = true,
            }
        };

        private ObservableCollection<ISeries> _VictorySeries = new ObservableCollection<ISeries>();


        public ObservableCollection<ISeries> VictorySeries
        {
            get => _VictorySeries;
            set => SetProperty(ref _VictorySeries, value);
        }

    }
}
