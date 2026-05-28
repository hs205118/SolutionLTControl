using System;
using System.Windows.Media;
using static LTBLL.Services.ServerDashboardService;

// 修改时间：2026-05-28  修改原因：服务器设备列表的 UI 视图模型，供 DashboardPanel 服务器数据 Tab 绑定
namespace LTBLL.Dashboard
{
  /// <summary>
  /// 服务器上单个设备的实时状态视图模型（XAML 绑定用）。
  /// </summary>
  public class ServerDeviceItemModel : BaseModel
  {
    private string _name = string.Empty;
    private string _sourceTypeLabel = string.Empty;
    private bool _isOnline;
    private string _lastDataTimeText = "--";
    private string _showValue = "--";
    private long _totalPackets;

    private static readonly SolidColorBrush _onlineBrush = new(Color.FromRgb(34, 197, 94));   // green-500
    private static readonly SolidColorBrush _offlineBrush = new(Color.FromRgb(148, 163, 184)); // gray-400
    private static readonly SolidColorBrush _onlineBadge = new(Color.FromRgb(20, 83, 45));    // green-bg
    private static readonly SolidColorBrush _offlineBadge = new(Color.FromRgb(51, 65, 85));   // slate-bg

    public string BusinessDeviceId { get; private set; } = string.Empty;
    public string HardwareId { get; private set; } = string.Empty;

    public string Name
    {
      get => _name;
      private set => SetProperty(ref _name, value);
    }

    public string SourceTypeLabel
    {
      get => _sourceTypeLabel;
      private set => SetProperty(ref _sourceTypeLabel, value);
    }

    public bool IsOnline
    {
      get => _isOnline;
      private set
      {
        if (SetProperty(ref _isOnline, value))
        {
          OnPropertyChanged(nameof(StatusText));
          OnPropertyChanged(nameof(StatusDotBrush));
          OnPropertyChanged(nameof(StatusBadgeBrush));
        }
      }
    }

    public string StatusText => IsOnline ? "在线" : "离线";

    /// <summary>状态指示点画刷。</summary>
    public SolidColorBrush StatusDotBrush => IsOnline ? _onlineBrush : _offlineBrush;

    /// <summary>在线/离线徽标背景色。</summary>
    public SolidColorBrush StatusBadgeBrush => IsOnline ? _onlineBadge : _offlineBadge;

    public string LastDataTimeText
    {
      get => _lastDataTimeText;
      private set => SetProperty(ref _lastDataTimeText, value);
    }

    public string ShowValue
    {
      get => _showValue;
      private set => SetProperty(ref _showValue, value);
    }

    public long TotalPackets
    {
      get => _totalPackets;
      private set => SetProperty(ref _totalPackets, value);
    }

    public ServerDeviceItemModel(ServerDeviceDto dto)
    {
      BusinessDeviceId = dto.BusinessDeviceId ?? string.Empty;
      HardwareId = dto.HardwareId ?? string.Empty;
      ApplyDto(dto);
    }

    public void ApplyDto(ServerDeviceDto dto)
    {
      Name = dto.Name ?? string.Empty;
      SourceTypeLabel = MapSourceType(dto.SourceType);
      IsOnline = dto.IsOnline;
      TotalPackets = dto.TotalPackets;
      ShowValue = string.IsNullOrWhiteSpace(dto.ShowValue) ? "--" : dto.ShowValue;
      LastDataTimeText = FormatTime(dto.LastDataTime);
    }

    private static string MapSourceType(string? t) => t switch
    {
      "relay" => "继电器",
      "manual" => "手动",
      _ when t?.StartsWith("wpf") == true => "WPF直连",
      _ => t ?? "未知"
    };

    private static string FormatTime(string? iso)
    {
      if (string.IsNullOrWhiteSpace(iso)) return "--";
      try
      {
        var dt = DateTime.Parse(iso).ToLocalTime();
        var span = DateTime.Now - dt;
        if (span.TotalSeconds < 60) return $"{(int)span.TotalSeconds}秒前";
        if (span.TotalMinutes < 60) return $"{(int)span.TotalMinutes}分钟前";
        if (span.TotalHours < 24) return $"{(int)span.TotalHours}小时前";
        return dt.ToString("MM-dd HH:mm");
      }
      catch { return "--"; }
    }
  }
}
