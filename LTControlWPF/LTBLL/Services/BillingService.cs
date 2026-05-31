using Newtonsoft.Json;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;

namespace LTBLL.Services
{
  public class BillingService
  {
    private readonly HttpClient _httpClient = new HttpClient();

    public async Task<BillingOrderResult> CreateOrderAsync(string serverUrl, string token, string channel, int categoryId)
    {
      var req = new HttpRequestMessage(HttpMethod.Post, $"{serverUrl.TrimEnd('/')}/api/billing/createOrder");
      req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
      req.Content = new StringContent(JsonConvert.SerializeObject(new
      {
        Channel = channel,
        CategoryId = categoryId
      }), Encoding.UTF8, "application/json");

      var resp = await _httpClient.SendAsync(req);
      var text = await resp.Content.ReadAsStringAsync();
      var data = JsonConvert.DeserializeObject<BillingOrderResponse>(text) ?? new BillingOrderResponse();
      return new BillingOrderResult
      {
        Success = data.Success,
        Message = data.Message ?? string.Empty,
        OrderNo = data.Data?.OrderNo ?? string.Empty,
        Channel = data.Data?.Channel ?? channel,
        AmountCent = data.Data?.AmountCent ?? 0,
        Status = data.Data?.Status ?? string.Empty,
        PayData = data.Data?.PayData == null ? string.Empty : JsonConvert.SerializeObject(data.Data.PayData, Formatting.Indented)
      };
    }

    public async Task<BillingOrderStatusResult> GetOrderStatusAsync(string serverUrl, string token, string orderNo)
    {
      var req = new HttpRequestMessage(HttpMethod.Get, $"{serverUrl.TrimEnd('/')}/api/billing/orderStatus?OrderNo={Uri.EscapeDataString(orderNo)}");
      req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
      var resp = await _httpClient.SendAsync(req);
      var text = await resp.Content.ReadAsStringAsync();
      var data = JsonConvert.DeserializeObject<BillingOrderStatusResponse>(text) ?? new BillingOrderStatusResponse();
      return data.Data ?? new BillingOrderStatusResult();
    }
  }

  public class BillingOrderResult
  {
    public bool Success { get; set; }
    public string Message { get; set; } = string.Empty;
    public string OrderNo { get; set; } = string.Empty;
    public string Channel { get; set; } = string.Empty;
    public int AmountCent { get; set; }
    public string Status { get; set; } = string.Empty;
    public string PayData { get; set; } = string.Empty;
  }

  public class BillingOrderStatusResult
  {
    public string OrderNo { get; set; } = string.Empty;
    public string Channel { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int AmountCent { get; set; }
    public string? PaidAt { get; set; }
  }

  internal class BillingOrderResponse
  {
    public bool Success { get; set; }
    public string? Message { get; set; }
    public BillingOrderData? Data { get; set; }
  }

  internal class BillingOrderData
  {
    public string OrderNo { get; set; } = string.Empty;
    public string Channel { get; set; } = string.Empty;
    public int AmountCent { get; set; }
    public string Status { get; set; } = string.Empty;
    public object? PayData { get; set; }
  }

  internal class BillingOrderStatusResponse
  {
    public bool Success { get; set; }
    public BillingOrderStatusResult? Data { get; set; }
  }
}
