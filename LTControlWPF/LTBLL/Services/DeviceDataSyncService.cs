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
    private readonly HttpClient _httpClient = new HttpClient();
    private readonly ConcurrentQueue<SyncPayload> _queue = new();
    private readonly Timer _flushTimer;
    private int _flushing;

    public DeviceDataSyncService()
    {
      _flushTimer = new Timer(_ => _ = FlushAsync(), null, TimeSpan.FromSeconds(3), TimeSpan.FromSeconds(3));
    }

    public void Enqueue(LocalDirectDeviceConfig config, LocalDirectDataUpdate update)
    {
      if (!config.EnableDataSync)
      {
        return;
      }

      if (string.IsNullOrWhiteSpace(Config.Cfg.UserToken))
      {
        return;
      }

      _queue.Enqueue(new SyncPayload
      {
        LocalDeviceConfigId = config.Id,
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
        while (_queue.TryDequeue(out var payload))
        {
          await UploadOneAsync(payload);
        }
      }
      finally
      {
        Interlocked.Exchange(ref _flushing, 0);
      }
    }

    private async Task UploadOneAsync(SyncPayload payload)
    {
      var serverUrl = Config.Cfg.ServerUrl?.Trim();
      if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(Config.Cfg.UserToken))
      {
        return;
      }

      var url = $"{serverUrl.TrimEnd('/')}/api/deviceData/uploadRealtime";
      var req = new HttpRequestMessage(HttpMethod.Post, url);
      req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", Config.Cfg.UserToken);
      req.Content = new StringContent(JsonConvert.SerializeObject(new
      {
        UserCode = payload.UserCode,
        LocalDeviceConfigId = payload.LocalDeviceConfigId,
        ConfigDeviceName = payload.LocalDeviceName,
        payload.Update.DeviceId,
        payload.Update.PortName,
        payload.Update.DeviceCode,
        InstrumentName = payload.Update.DeviceName,
        payload.Update.UnitCode,
        payload.Update.UnitName,
        payload.Update.Material,
        payload.Update.Value,
        payload.Update.ShowValue,
        CreateTime = payload.Update.CreateTime
      }), Encoding.UTF8, "application/json");

      try
      {
        var resp = await _httpClient.SendAsync(req);
        if (!resp.IsSuccessStatusCode)
        {
          LogWriter.W($"DeviceDataSync HTTP {(int)resp.StatusCode}");
        }
      }
      catch (Exception ex)
      {
        LogWriter.W("DeviceDataSync: " + ex.Message);
      }
    }

    public void Dispose()
    {
      _flushTimer.Dispose();
      _httpClient.Dispose();
    }

    private class SyncPayload
    {
      public string LocalDeviceConfigId { get; set; } = string.Empty;
      public string LocalDeviceName { get; set; } = string.Empty;
      public string UserCode { get; set; } = string.Empty;
      public LocalDirectDataUpdate Update { get; set; } = new();
    }
  }
}
