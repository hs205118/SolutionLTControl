using LTBLL.Models;
using LiveChartsCore;
using LiveChartsCore.Defaults;
using LiveChartsCore.SkiaSharpView;
using System;
using System.Collections.ObjectModel;
using System.Linq;

namespace LTBLL.Dashboard
{
  public class DashboardFeedRowModel : BaseModel
  {
    public DateTime Time { get; set; }
    public string DeviceDisplayName { get; set; } = string.Empty;
    public string PortName { get; set; } = string.Empty;
    public string ShowValue { get; set; } = string.Empty;
    public string UnitName { get; set; } = string.Empty;
    public string Material { get; set; } = string.Empty;
    public string DeviceName { get; set; } = string.Empty;

    public string TimeText => Time.ToString("HH:mm:ss");
  }

  public class LocalDirectChannelModel : BaseModel
  {
    private string _deviceName = string.Empty;
    private string _material = string.Empty;
    private string _unitName = string.Empty;
    private string _currValue = "--";
    private string _lastUpdate = "--";

    public string DeviceName
    {
      get => _deviceName;
      set => SetProperty(ref _deviceName, value);
    }

    public string Material
    {
      get => _material;
      set => SetProperty(ref _material, value);
    }

    public string UnitName
    {
      get => _unitName;
      set => SetProperty(ref _unitName, value);
    }

    public string CurrValue
    {
      get => _currValue;
      set => SetProperty(ref _currValue, value);
    }

    public string LastUpdate
    {
      get => _lastUpdate;
      set => SetProperty(ref _lastUpdate, value);
    }

    public void ApplyLiveReading(string showValue, DateTime createTime)
    {
      CurrValue = showValue;
      LastUpdate = createTime.ToString("HH:mm:ss");
    }
  }

  public class LocalDirectDeviceItemModel : BaseModel
  {
    private LocalDirectConnectionStatus _status = LocalDirectConnectionStatus.Disconnected;
    private string _statusText = "未绑定";
    private bool _isRecording;
    private bool _isRecordChanging;
    private bool _hasLiveData;
    private bool _enableDataSync;
    private bool _isSelected;
    private bool _isCollapsed;

    public LocalDirectDeviceConfig Config { get; }

    public ObservableCollection<DashboardFeedRowModel> RecentLiveItems { get; } = new();
    public ObservableCollection<DashboardFeedRowModel> RecordedItems { get; } = new();
    public ObservableCollection<ISeries> RecordedChartSeries { get; } = new();
    public ObservableCollection<DateTimePoint> RecordedChartPoints { get; } = new();

    public LocalDirectDeviceItemModel(LocalDirectDeviceConfig config)
    {
      Config = config;
      _enableDataSync = config.EnableDataSync;
      EnsureChartSeries();
    }

    public string Id => Config.Id;

    public string DisplayName => Config.DisplayName;

    public string PortName => string.IsNullOrWhiteSpace(Config.PortName) ? "未绑定串口" : Config.PortName;

    public int BaudRate => Config.BaudRate;

    public bool IsBound => Status == LocalDirectConnectionStatus.Connected;

    /// <summary>串口采集开始后显示停止采集</summary>
    public bool IsPortActionUnbind => IsBound;

    public string PortActionText => IsBound ? "停止采集" : "选择串口";

    public bool CanCancelConnect =>
        Status == LocalDirectConnectionStatus.Connecting
        && !string.IsNullOrWhiteSpace(Config.PortName);

    public string RecordActionText => IsRecordChanging ? "处理中..." : IsRecording ? "结束采集" : "开始采集";

    public bool IsSelected
    {
      get => _isSelected;
      set => SetProperty(ref _isSelected, value);
    }

    public bool IsCollapsed
    {
      get => _isCollapsed;
      set => SetProperty(ref _isCollapsed, value);
    }

    public bool EnableDataSync
    {
      get => _enableDataSync;
      set
      {
        if (SetProperty(ref _enableDataSync, value))
        {
          Config.EnableDataSync = value;
        }
      }
    }

    public bool IsRecording
    {
      get => _isRecording;
      set
      {
        if (SetProperty(ref _isRecording, value))
        {
          OnPropertyChanged(nameof(CanStartRecording));
          OnPropertyChanged(nameof(CanStopRecording));
          OnPropertyChanged(nameof(CanUseRecordButton));
          OnPropertyChanged(nameof(RecordActionText));
        }
      }
    }

    public bool IsRecordChanging
    {
      get => _isRecordChanging;
      set
      {
        if (SetProperty(ref _isRecordChanging, value))
        {
          OnPropertyChanged(nameof(CanStartRecording));
          OnPropertyChanged(nameof(CanStopRecording));
          OnPropertyChanged(nameof(CanUseRecordButton));
          OnPropertyChanged(nameof(RecordActionText));
        }
      }
    }

    public bool HasLiveData
    {
      get => _hasLiveData;
      set
      {
        if (SetProperty(ref _hasLiveData, value))
        {
          OnPropertyChanged(nameof(CanStartRecording));
        }
      }
    }

    public bool CanStartRecording => IsBound && !IsRecording && !IsRecordChanging;

    public bool CanStopRecording => IsRecording && !IsRecordChanging;

    /// <summary>开始采集可点（已连接）；结束采集可点（采集中）</summary>
    public bool CanUseRecordButton => !IsRecordChanging && (IsRecording || CanStartRecording);

    public bool ShowRecordChart => IsRecording;

    public LocalDirectConnectionStatus Status
    {
      get => _status;
      set
      {
        if (SetProperty(ref _status, value))
        {
          StatusText = value switch
          {
            LocalDirectConnectionStatus.Connecting => "采集连接中…",
            LocalDirectConnectionStatus.Connected => HasLiveData ? "采集中" : "串口已连接",
            _ => string.IsNullOrWhiteSpace(Config.PortName) ? "未选择串口" : "待采集"
          };
          OnPropertyChanged(nameof(IsBound));
          OnPropertyChanged(nameof(IsPortActionUnbind));
          OnPropertyChanged(nameof(PortActionText));
          OnPropertyChanged(nameof(CanCancelConnect));
          OnPropertyChanged(nameof(PortName));
          OnPropertyChanged(nameof(CanStartRecording));
          OnPropertyChanged(nameof(CanStopRecording));
          OnPropertyChanged(nameof(CanUseRecordButton));
          OnPropertyChanged(nameof(ShowRecordChart));
        }
      }
    }

    public string StatusText
    {
      get => _statusText;
      set => SetProperty(ref _statusText, value);
    }

    private LocalDirectChannelModel? _liveChannel;

    public LocalDirectChannelModel? LiveChannel
    {
      get => _liveChannel;
      private set => SetProperty(ref _liveChannel, value);
    }

    public void ApplyLiveData(LocalDirectDataUpdate update)
    {
      HasLiveData = true;
      if (Status == LocalDirectConnectionStatus.Connected)
      {
        StatusText = "采集中";
      }

      EnsureLiveChannel(update);
      LiveChannel!.ApplyLiveReading(update.ShowValue, update.CreateTime);

      var row = CreateFeedRow(update);
      InsertRecent(RecentLiveItems, row, 10);

      if (!IsRecording)
      {
        return;
      }

      InsertRecent(RecordedItems, row, 100);
      RecordedChartPoints.Add(new DateTimePoint(update.CreateTime, update.Value));
      while (RecordedChartPoints.Count > 200)
      {
        RecordedChartPoints.RemoveAt(0);
      }
    }

    public void ApplySnapshot(string showValue, string deviceName, string unitName, string material, DateTime time)
    {
      HasLiveData = true;
      if (Status == LocalDirectConnectionStatus.Connected)
      {
        StatusText = "采集中";
      }

      if (LiveChannel == null)
      {
        LiveChannel = new LocalDirectChannelModel
        {
          DeviceName = deviceName,
          Material = material,
          UnitName = unitName
        };
      }
      else
      {
        LiveChannel.DeviceName = deviceName;
        LiveChannel.Material = material;
        LiveChannel.UnitName = unitName;
      }

      LiveChannel.ApplyLiveReading(showValue, time);
    }

    public void ImportRecentRows(IEnumerable<DashboardFeedRowModel> rows)
    {
      RecentLiveItems.Clear();
      foreach (var row in rows.Take(10))
      {
        RecentLiveItems.Add(row);
      }
    }

    public void BeginRecordingSession()
    {
      IsRecording = true;
      OnPropertyChanged(nameof(ShowRecordChart));
    }

    public void StopRecordingSession()
    {
      IsRecording = false;
      OnPropertyChanged(nameof(ShowRecordChart));
    }

    public void ClearLiveDisplay()
    {
      HasLiveData = false;
      LiveChannel = null;
      RecentLiveItems.Clear();
    }

    public void ResetOnUnbind()
    {
      StopRecordingSession();
      ClearLiveDisplay();
      RecordedItems.Clear();
      RecordedChartPoints.Clear();
      Status = LocalDirectConnectionStatus.Disconnected;
    }

    public void RefreshConfigDisplay()
    {
      OnPropertyChanged(nameof(DisplayName));
      OnPropertyChanged(nameof(PortName));
      OnPropertyChanged(nameof(BaudRate));
      OnPropertyChanged(nameof(EnableDataSync));
      OnPropertyChanged(nameof(IsPortActionUnbind));
      OnPropertyChanged(nameof(PortActionText));
      OnPropertyChanged(nameof(CanCancelConnect));
    }

    private void EnsureLiveChannel(LocalDirectDataUpdate update)
    {
      if (LiveChannel == null)
      {
        LiveChannel = new LocalDirectChannelModel
        {
          DeviceName = update.DeviceName,
          Material = update.Material,
          UnitName = update.UnitName
        };
      }
      else
      {
        LiveChannel.DeviceName = update.DeviceName;
        LiveChannel.Material = update.Material;
        LiveChannel.UnitName = update.UnitName;
      }
    }

    private DashboardFeedRowModel CreateFeedRow(LocalDirectDataUpdate update)
    {
      return new DashboardFeedRowModel
      {
        Time = update.CreateTime,
        DeviceDisplayName = DisplayName,
        PortName = update.PortName,
        ShowValue = update.ShowValue,
        UnitName = update.UnitName,
        Material = update.Material,
        DeviceName = update.DeviceName
      };
    }

    private static void InsertRecent(ObservableCollection<DashboardFeedRowModel> target, DashboardFeedRowModel row, int max)
    {
      target.Insert(0, row);
      while (target.Count > max)
      {
        target.RemoveAt(target.Count - 1);
      }
    }

    private void EnsureChartSeries()
    {
      if (RecordedChartSeries.Count > 0)
      {
        return;
      }

      RecordedChartSeries.Add(new LineSeries<DateTimePoint>
      {
        Values = RecordedChartPoints,
        GeometrySize = 0,
        LineSmoothness = 0,
        Name = "采集值"
      });
    }
  }
}
