using System;
using System.Collections.Generic;

namespace LTBLL.Models
{
  public enum LocalDirectConnectionStatus
  {
    Disconnected,
    Connecting,
    Connected
  }

  /// <summary>
  /// 用户配置的本地直连设备（持久化）
  /// </summary>
  public class LocalDirectDeviceConfig
  {
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string DisplayName { get; set; } = string.Empty;
  /// <summary>连接时选择，添加设备时可留空</summary>
    public string PortName { get; set; } = string.Empty;
    public int BaudRate { get; set; } = 2400;
    public bool EnableDataSync { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public DateTime UpdatedAt { get; set; } = DateTime.Now;
    /// <summary>最近一次连接成功时间，用于列表排序</summary>
    public DateTime? LastConnectedAt { get; set; }
  }

  public class LocalDirectDeviceStoreFile
  {
    public List<LocalDirectDeviceConfig> Devices { get; set; } = new();
  }

  public class LocalDirectDataUpdate
  {
    public string ConfigId { get; set; } = string.Empty;
    public string PortName { get; set; } = string.Empty;
    public string DeviceId { get; set; } = string.Empty;
    public string DeviceName { get; set; } = string.Empty;
    public string UnitName { get; set; } = string.Empty;
    public string Material { get; set; } = string.Empty;
    public string ShowValue { get; set; } = string.Empty;
    public double Value { get; set; }
    public byte DeviceCode { get; set; }
    public byte UnitCode { get; set; }
    public byte[]? RawData { get; set; }
    public string? RawPacketHex => RawData != null ? BitConverter.ToString(RawData).Replace("-", "").ToLower() : null;
    public DateTime CreateTime { get; set; }
  }
}
