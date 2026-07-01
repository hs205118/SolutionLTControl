using LTBLL.Models;
using LTBLL.Utils;
using Newtonsoft.Json;
using System;
using System.Collections.Concurrent;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace LTBLL.Services
{
  /// <summary>
  /// 看板记录数据同步到服务器（设备实时数据表）
  /// </summary>
  public class DeviceDataSyncService : IDisposable
  {
    private const int MaxQueueSize = 5000;
    private const int MaxFlushPerTick = 200;
    private const int MaxRetryCount = 3;
    private readonly HttpClient _httpClient = new HttpClient
    {
      Timeout = TimeSpan.FromSeconds(15)
    };
    private readonly ConcurrentQueue<SyncPayload> _queue = new();
    private readonly Timer _flushTimer;
    private int _flushing;

    public DeviceDataSyncService()
    {
      _flushTimer = new Timer(_ => _ = FlushAsync(), null, TimeSpan.FromSeconds(3), TimeSpan.FromSeconds(3));
    }

    public void Enqueue(LocalDirectDeviceConfig config, LocalDirectDataUpdate update)
    {
      if (!Config.Cfg.EnableDataSync)
      {
        return;
      }

      if (string.IsNullOrWhiteSpace(Config.Cfg.UserToken))
      {
        return;
      }

      // 修改时间：2026-05-28  修改原因：必须使用服务器分配的 ServerDeviceId，本地 Id 在服务器无效
      if (string.IsNullOrWhiteSpace(config.ServerDeviceId))
      {
        return;
      }

      if (_queue.Count >= MaxQueueSize)
      {
        LogWriter.W($"DeviceDataSync queue full, drop packet. queue={_queue.Count}");
        return;
      }

      _queue.Enqueue(new SyncPayload
      {
        ServerDeviceId = config.ServerDeviceId!,
        LocalDeviceName = config.DisplayName,
        UserCode = Config.Cfg.UserCode,
        Update = update
      });
    }

    private async Task FlushAsync()
    {
      if (Interlocked.CompareExchange(ref _flushing, 1, 0) != 0)
      {
        return;
      }

      try
      {
        var processed = 0;
        while (processed < MaxFlushPerTick && _queue.TryDequeue(out var payload))
        {
          processed++;
          var ok = await UploadOneAsync(payload);
          if (!ok && payload.RetryCount < MaxRetryCount)
          {
            payload.RetryCount++;
            _queue.Enqueue(payload);
            break;
          }
        }
      }
      finally
      {
        Interlocked.Exchange(ref _flushing, 0);
      }
    }

    private async Task<bool> UploadOneAsync(SyncPayload payload)
    {
      var serverUrl = Config.Cfg.ServerUrl?.Trim();
      if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(Config.Cfg.UserToken))
      {
        return false;
      }

      var url = $"{serverUrl.TrimEnd('/')}/api/measurement/upload";
      var req = new HttpRequestMessage(HttpMethod.Post, url);
      req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", Config.Cfg.UserToken);
      req.Content = new StringContent(JsonConvert.SerializeObject(new
      {
        // 修改时间：2026-05-28  修改原因：使用服务器分配的 ServerDeviceId 作为 BusinessDeviceId
        BusinessDeviceId = payload.ServerDeviceId,
        Measurements = new[]
        {
          new
          {
            Value = payload.Update.Value,
            ShowValue = payload.Update.ShowValue,
            DeviceCode = (int)payload.Update.DeviceCode,
            UnitCode = (int)payload.Update.UnitCode,
            DecimalPlaces = 0,
            MeasuredAt = payload.Update.CreateTime.ToString("o"),
            RawPacketHex = payload.Update.RawPacketHex ?? ""
          }
        }
      }), Encoding.UTF8, "application/json");

      try
      {
        var resp = await _httpClient.SendAsync(req);
        var text = await HttpJsonHelper.ReadTextAsync(resp);
        if (!resp.IsSuccessStatusCode)
        {
          LogWriter.W($"DeviceDataSync HTTP {(int)resp.StatusCode}: {HttpJsonHelper.Summarize(text)}");
          return false;
        }
        var data = HttpJsonHelper.DeserializeObject<CommonResponse>(text, "DeviceDataSync.Upload");
        if (data?.Success != true)
        {
          LogWriter.W($"DeviceDataSync failed: {data?.Message ?? HttpJsonHelper.Summarize(text)}");
          return false;
        }
        return true;
      }
      catch (Exception ex)
      {
        LogWriter.W("DeviceDataSync: " + ex.Message);
        return false;
      }
    }

    public void Dispose()
    {
      _flushTimer.Dispose();
      _httpClient.Dispose();
    }

    private class SyncPayload
    {
      // 修改时间：2026-05-28  修改原因：改为使用服务器 ServerDeviceId
      public string ServerDeviceId { get; set; } = string.Empty;
      public string LocalDeviceName { get; set; } = string.Empty;
      public string UserCode { get; set; } = string.Empty;
      public LocalDirectDataUpdate Update { get; set; } = new();
      public int RetryCount { get; set; }
    }

    private class CommonResponse
    {
      [JsonProperty("Success")]
      public bool Success { get; set; }

      [JsonProperty("Message")]
      public string? Message { get; set; }
    }
  }
}
