using LTBLL.Dashboard;
using LTBLL.Utils;
using Newtonsoft.Json;
using System;
using System.Collections.ObjectModel;
using System.IO;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;

// 修改时间：2026-05-28  修改原因：新增服务器看板服务，通过 SSE 实时接收服务器设备数据
namespace LTBLL.Services
{
  /// <summary>
  /// 通过 SSE（Server-Sent Events）实时拉取服务器设备数据。
  /// 连接策略：登录后自动连接，断线后指数退避重连，登出后停止。
  /// </summary>
  public class ServerDashboardService : IDisposable
  {
    private static readonly HttpClient _httpClient = new();
    private readonly SessionService _sessionService = new();
    private CancellationTokenSource? _cts;
    private int _disposed;

    /// <summary>连接状态描述（UI 绑定用）</summary>
    public string StatusText { get; private set; } = "未连接";

    /// <summary>是否处于连接中（可用于显示旋转图标）</summary>
    public bool IsConnecting { get; private set; }

    /// <summary>是否已建立 SSE 连接</summary>
    public bool IsConnected { get; private set; }

    /// <summary>服务器设备列表（UI 线程安全，供 XAML 绑定）</summary>
    public ObservableCollection<ServerDeviceItemModel> Devices { get; } = new();

    public event EventHandler? StatusChanged;
    public event EventHandler? DevicesUpdated;

    /// <summary>（重）启动 SSE 连接，若已在运行则先停止。</summary>
    public void Start()
    {
      Stop();
      _cts = new CancellationTokenSource();
      _ = RunLoopAsync(_cts.Token);
    }

    /// <summary>停止 SSE 连接，清空设备列表。</summary>
    public void Stop()
    {
      _cts?.Cancel();
      _cts = null;
      SetStatus(false, false, "未连接");
      RunOnUiThread(Devices.Clear);
    }

    private async Task RunLoopAsync(CancellationToken ct)
    {
      var delay = TimeSpan.FromSeconds(2);
      const int maxDelaySec = 30;

      while (!ct.IsCancellationRequested)
      {
        var serverUrl = Config.Cfg.ServerUrl?.Trim();
        var token = Config.Cfg.UserToken?.Trim();

        if (string.IsNullOrWhiteSpace(serverUrl))
        {
          SetStatus(false, false, "请先登录");
          return;
        }

        // 修改时间：2026-06-01  修改原因：SSE 连接前先静默续签会话，避免 token 过期后持续提示重新登录
        var sessionReady = await _sessionService.EnsureSessionAvailableAsync(validateToken: true);
        token = Config.Cfg.UserToken?.Trim();
        if (!sessionReady || string.IsNullOrWhiteSpace(token))
        {
          SetStatus(false, false, "请先登录");
          return;
        }

        SetStatus(true, false, "连接中…");

        try
        {
          var url = $"{serverUrl.TrimEnd('/')}/api/dashboard/userstream?token={Uri.EscapeDataString(token)}";
          using var req = new HttpRequestMessage(HttpMethod.Get, url);
          req.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("text/event-stream"));

          using var resp = await _httpClient.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, ct);
          if (!resp.IsSuccessStatusCode)
          {
            SetStatus(false, false, $"服务器返回 {(int)resp.StatusCode}，重试中…");
            await Task.Delay(delay, ct);
            delay = TimeSpan.FromSeconds(Math.Min(delay.TotalSeconds * 2, maxDelaySec));
            continue;
          }

          SetStatus(false, true, "实时连接");
          delay = TimeSpan.FromSeconds(2); // 重置退避

          using var stream = await resp.Content.ReadAsStreamAsync(ct);
          using var reader = new StreamReader(stream);

          while (!ct.IsCancellationRequested)
          {
            var line = await reader.ReadLineAsync(ct);
            if (line == null) break; // 连接关闭
            if (line.StartsWith("data: ", StringComparison.Ordinal))
            {
              var json = line.Substring(6);
              ProcessEvent(json);
            }
          }
        }
        catch (OperationCanceledException)
        {
          break;
        }
        catch (Exception ex)
        {
          LogWriter.W("ServerDashboard SSE error: " + ex.Message);
        }

        if (ct.IsCancellationRequested) break;
        SetStatus(false, false, "重连中…");
        await Task.Delay(delay, ct).ConfigureAwait(false);
        delay = TimeSpan.FromSeconds(Math.Min(delay.TotalSeconds * 2, maxDelaySec));
      }

      SetStatus(false, false, "未连接");
    }

    private void ProcessEvent(string json)
    {
      try
      {
        var payload = JsonConvert.DeserializeObject<SsePayload>(json);
        if (payload?.Devices == null) return;

        RunOnUiThread(() =>
        {
          // 更新或新增
          var seenIds = new System.Collections.Generic.HashSet<string>(StringComparer.Ordinal);
          foreach (var dto in payload.Devices)
          {
            if (string.IsNullOrWhiteSpace(dto.BusinessDeviceId)) continue;
            seenIds.Add(dto.BusinessDeviceId!);

            var existing = FindById(dto.BusinessDeviceId!);
            if (existing != null)
            {
              existing.ApplyDto(dto);
            }
            else
            {
              Devices.Add(new ServerDeviceItemModel(dto));
            }
          }

          // 移除服务器已删除的
          for (int i = Devices.Count - 1; i >= 0; i--)
          {
            if (!seenIds.Contains(Devices[i].BusinessDeviceId))
              Devices.RemoveAt(i);
          }

          DevicesUpdated?.Invoke(this, EventArgs.Empty);
        });
      }
      catch (Exception ex)
      {
        LogWriter.W("ServerDashboard malformed event: " + ex.Message);
      }
    }

    private ServerDeviceItemModel? FindById(string id)
    {
      foreach (var d in Devices)
        if (d.BusinessDeviceId == id) return d;
      return null;
    }

    private void SetStatus(bool connecting, bool connected, string text)
    {
      IsConnecting = connecting;
      IsConnected = connected;
      StatusText = text;
      StatusChanged?.Invoke(this, EventArgs.Empty);
    }

    private static void RunOnUiThread(Action a)
    {
      if (Application.Current?.Dispatcher?.CheckAccess() == false)
        Application.Current.Dispatcher.Invoke(a);
      else
        a();
    }

    public void Dispose()
    {
      if (Interlocked.Exchange(ref _disposed, 1) != 0) return;
      Stop();
    }

    // ── JSON DTOs ──────────────────────────────────────────────

    internal class SsePayload
    {
      [JsonProperty("devices")]
      public System.Collections.Generic.List<ServerDeviceDto>? Devices { get; set; }

      [JsonProperty("serverTime")]
      public string? ServerTime { get; set; }
    }

    public class ServerDeviceDto
    {
      [JsonProperty("businessDeviceId")]
      public string? BusinessDeviceId { get; set; }

      [JsonProperty("name")]
      public string? Name { get; set; }

      [JsonProperty("hardwareId")]
      public string? HardwareId { get; set; }

      [JsonProperty("sourceType")]
      public string? SourceType { get; set; }

      [JsonProperty("isOnline")]
      public bool IsOnline { get; set; }

      [JsonProperty("lastDataTime")]
      public string? LastDataTime { get; set; }

      [JsonProperty("showValue")]
      public string? ShowValue { get; set; }

      [JsonProperty("totalPackets")]
      public long TotalPackets { get; set; }
    }
  }
}
