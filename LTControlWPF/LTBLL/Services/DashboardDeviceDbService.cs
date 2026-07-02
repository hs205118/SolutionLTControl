using Dapper;
using LTBLL.Models;
using LTCore.Model;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Data.SQLite;
using System.IO;
using System.Linq;

namespace LTBLL.Services
{
  /// <summary>
  /// 看板本地设备表与设备历史数据表（SQLite）
  /// </summary>
  public class DashboardDeviceDbService
  {
    private readonly string _dbPath;
    private readonly object _lock = new();

    public DashboardDeviceDbService()
    {
      var dir = Path.Combine(
          Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
          "LTControl");
      Directory.CreateDirectory(dir);
      _dbPath = Path.Combine(dir, "dashboard.db");
      EnsureSchema();
      MigrateFromJsonIfNeeded();
    }

    public string DbPath => _dbPath;

    private void EnsureSchema()
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        conn.Execute(@"
          CREATE TABLE IF NOT EXISTS DashboardDevice (
            Id TEXT PRIMARY KEY,
            DisplayName TEXT NOT NULL,
            PortName TEXT,
            BaudRate INTEGER NOT NULL DEFAULT 2400,
            EnableDataSync INTEGER NOT NULL DEFAULT 0,
            CreatedAt TEXT NOT NULL,
            UpdatedAt TEXT NOT NULL
          );");

        conn.Execute(@"
          CREATE TABLE IF NOT EXISTS DashboardDeviceData (
            Id TEXT PRIMARY KEY,
            DeviceConfigId TEXT NOT NULL,
            CreateTime TEXT NOT NULL,
            DeviceId TEXT,
            Data BLOB,
            PortName TEXT,
            DeviceCode INTEGER,
            DeviceName TEXT,
            UnitCode INTEGER,
            UnitName TEXT,
            Material TEXT,
            Value REAL,
            ShowValue TEXT,
            FOREIGN KEY (DeviceConfigId) REFERENCES DashboardDevice(Id)
          );");

        conn.Execute(@"
          CREATE INDEX IF NOT EXISTS IX_DashboardDeviceData_ConfigTime
          ON DashboardDeviceData(DeviceConfigId, CreateTime DESC);");

        EnsureDeviceColumn(conn, "LastConnectedAt", "TEXT");
        // 修改时间：2026-05-28  修改原因：存储服务器分配的 business_device_id，支持数据同步
        EnsureDeviceColumn(conn, "ServerDeviceId", "TEXT");
        EnsureDeviceColumn(conn, "SortOrder", "INTEGER NOT NULL DEFAULT 0");

        conn.Execute(@"
          CREATE TABLE IF NOT EXISTS DashboardMeta (
            Key TEXT PRIMARY KEY,
            Value TEXT NOT NULL
          );");
      }
    }

    private static void EnsureDeviceColumn(SQLiteConnection conn, string columnName, string columnType)
    {
      var columns = conn.Query<TableInfoRow>("PRAGMA table_info(DashboardDevice);")
          .Select(c => c.name)
          .ToList();
      if (columns.Any(c => string.Equals(c, columnName, StringComparison.OrdinalIgnoreCase)))
      {
        return;
      }

      conn.Execute($"ALTER TABLE DashboardDevice ADD COLUMN {columnName} {columnType};");
    }

    private class TableInfoRow
    {
      public string name { get; set; } = string.Empty;
    }

    private void MigrateFromJsonIfNeeded()
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        if (IsMetaSet(conn, "JsonMigrated"))
        {
          return;
        }

        var jsonPath = Path.Combine(
            Path.GetDirectoryName(_dbPath)!,
            "local_direct_devices.json");
        if (File.Exists(jsonPath))
        {
          try
          {
            var json = File.ReadAllText(jsonPath);
            var data = JsonConvert.DeserializeObject<LocalDirectDeviceStoreFile>(json)
                       ?? new LocalDirectDeviceStoreFile();
            foreach (var device in data.Devices)
            {
              UpsertDeviceInternal(conn, device);
            }
          }
          catch
          {
            // ignore broken legacy file
          }
        }

        SetMeta(conn, "JsonMigrated", "1");
      }
    }

    private static bool IsMetaSet(SQLiteConnection conn, string key)
    {
      var value = conn.ExecuteScalar<string>(
          "SELECT Value FROM DashboardMeta WHERE Key=@Key",
          new { Key = key });
      return !string.IsNullOrEmpty(value);
    }

    private static void SetMeta(SQLiteConnection conn, string key, string value)
    {
      conn.Execute(@"
        INSERT INTO DashboardMeta (Key, Value) VALUES (@Key, @Value)
        ON CONFLICT(Key) DO UPDATE SET Value=excluded.Value",
          new { Key = key, Value = value });
    }

    public List<LocalDirectDeviceConfig> LoadAllDevices()
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        var rows = conn.Query<DashboardDeviceRow>(@"
          SELECT * FROM DashboardDevice
          ORDER BY
            SortOrder ASC,
            CASE WHEN LastConnectedAt IS NULL OR LastConnectedAt = '' THEN 1 ELSE 0 END,
            LastConnectedAt DESC,
            CreatedAt ASC").ToList();
        return rows.Select(ToConfig).ToList();
      }
    }

    public void SaveDevice(LocalDirectDeviceConfig config)
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        UpsertDeviceInternal(conn, config);
      }
    }

    public void SaveAllDevices(IEnumerable<LocalDirectDeviceConfig> devices)
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        using var tx = conn.BeginTransaction();
        conn.Execute("DELETE FROM DashboardDevice", transaction: tx);
        foreach (var device in devices.OrderBy(d => d.SortOrder).ThenBy(d => d.CreatedAt))
        {
          UpsertDeviceInternal(conn, device, tx);
        }
        tx.Commit();
      }
    }

    public void SaveDeviceSortOrders(IEnumerable<LocalDirectDeviceConfig> devices)
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        using var tx = conn.BeginTransaction();
        foreach (var device in devices)
        {
          conn.Execute(@"
            UPDATE DashboardDevice
            SET SortOrder=@SortOrder
            WHERE Id=@Id",
              new { device.Id, device.SortOrder },
              transaction: tx);
        }
        tx.Commit();
      }
    }

    public void DeleteDevice(string id)
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        conn.Execute("DELETE FROM DashboardDeviceData WHERE DeviceConfigId=@Id", new { Id = id });
        conn.Execute("DELETE FROM DashboardDevice WHERE Id=@Id", new { Id = id });
      }
    }

    public void AddDeviceData(string deviceConfigId, LocalDirectDataUpdate update)
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        conn.Execute(@"
          INSERT INTO DashboardDeviceData
          (Id, DeviceConfigId, CreateTime, DeviceId, Data, PortName, DeviceCode, DeviceName,
           UnitCode, UnitName, Material, Value, ShowValue)
          VALUES
          (@Id, @DeviceConfigId, @CreateTime, @DeviceId, @Data, @PortName, @DeviceCode, @DeviceName,
           @UnitCode, @UnitName, @Material, @Value, @ShowValue)",
            new
            {
              Id = Guid.NewGuid().ToString("N"),
              DeviceConfigId = deviceConfigId,
              CreateTime = update.CreateTime.ToString("yyyy-MM-dd HH:mm:ss.fff"),
              DeviceId = update.DeviceId,
              Data = update.RawData,
              PortName = update.PortName,
              DeviceCode = update.DeviceCode,
              DeviceName = update.DeviceName,
              UnitCode = update.UnitCode,
              UnitName = update.UnitName,
              Material = update.Material,
              Value = update.Value,
              ShowValue = update.ShowValue
            });
      }
    }

    public List<DashboardRecordedRowModel> QueryRecentData(string deviceConfigId, int maxCount = 100)
    {
      lock (_lock)
      {
        using var conn = OpenConnection();
        return conn.Query<DashboardRecordedRowModel>(@"
          SELECT CreateTime, ShowValue, UnitName, Material, PortName, DeviceName
          FROM DashboardDeviceData
          WHERE DeviceConfigId=@DeviceConfigId
          ORDER BY CreateTime DESC
          LIMIT @MaxCount",
            new { DeviceConfigId = deviceConfigId, MaxCount = maxCount }).ToList();
      }
    }

    private static void UpsertDeviceInternal(
        SQLiteConnection conn,
        LocalDirectDeviceConfig config,
        SQLiteTransaction? tx = null)
    {
      conn.Execute(@"
        INSERT INTO DashboardDevice
          (Id, DisplayName, PortName, BaudRate, EnableDataSync, CreatedAt, UpdatedAt, LastConnectedAt, ServerDeviceId, SortOrder)
        VALUES
          (@Id, @DisplayName, @PortName, @BaudRate, @EnableDataSync, @CreatedAt, @UpdatedAt, @LastConnectedAt, @ServerDeviceId, @SortOrder)
        ON CONFLICT(Id) DO UPDATE SET
          DisplayName=excluded.DisplayName,
          PortName=excluded.PortName,
          BaudRate=excluded.BaudRate,
          EnableDataSync=excluded.EnableDataSync,
          UpdatedAt=excluded.UpdatedAt,
          LastConnectedAt=excluded.LastConnectedAt,
          ServerDeviceId=excluded.ServerDeviceId,
          SortOrder=excluded.SortOrder",
          new
          {
            config.Id,
            config.DisplayName,
            PortName = string.IsNullOrWhiteSpace(config.PortName) ? null : config.PortName,
            config.BaudRate,
            EnableDataSync = config.EnableDataSync ? 1 : 0,
            CreatedAt = config.CreatedAt.ToString("yyyy-MM-dd HH:mm:ss"),
            UpdatedAt = config.UpdatedAt.ToString("yyyy-MM-dd HH:mm:ss"),
            LastConnectedAt = config.LastConnectedAt?.ToString("yyyy-MM-dd HH:mm:ss"),
            config.ServerDeviceId,
            config.SortOrder
          },
          transaction: tx);
    }

    private static LocalDirectDeviceConfig ToConfig(DashboardDeviceRow row)
    {
      return new LocalDirectDeviceConfig
      {
        Id = row.Id,
        DisplayName = row.DisplayName,
        PortName = row.PortName ?? string.Empty,
        BaudRate = row.BaudRate,
        EnableDataSync = row.EnableDataSync == 1,
        CreatedAt = DateTime.TryParse(row.CreatedAt, out var created) ? created : DateTime.Now,
        UpdatedAt = DateTime.TryParse(row.UpdatedAt, out var updated) ? updated : DateTime.Now,
        LastConnectedAt = string.IsNullOrWhiteSpace(row.LastConnectedAt)
            ? null
            : DateTime.TryParse(row.LastConnectedAt, out var lastConnected) ? lastConnected : null,
        ServerDeviceId = string.IsNullOrWhiteSpace(row.ServerDeviceId) ? null : row.ServerDeviceId,
        SortOrder = row.SortOrder
      };
    }

    private SQLiteConnection OpenConnection()
    {
      var conn = new SQLiteConnection($"Data Source={_dbPath}");
      conn.Open();
      return conn;
    }

    private class DashboardDeviceRow
    {
      public string Id { get; set; } = string.Empty;
      public string DisplayName { get; set; } = string.Empty;
      public string? PortName { get; set; }
      public int BaudRate { get; set; }
      public int EnableDataSync { get; set; }
      public string CreatedAt { get; set; } = string.Empty;
      public string UpdatedAt { get; set; } = string.Empty;
      public string? LastConnectedAt { get; set; }
      public string? ServerDeviceId { get; set; }
      public int SortOrder { get; set; }
    }
  }

  public class DashboardRecordedRowModel
  {
    public string CreateTime { get; set; } = string.Empty;
    public string ShowValue { get; set; } = string.Empty;
    public string UnitName { get; set; } = string.Empty;
    public string Material { get; set; } = string.Empty;
    public string PortName { get; set; } = string.Empty;
    public string DeviceName { get; set; } = string.Empty;
  }
}
