using Newtonsoft.Json;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;

namespace LTBLL.Services
{
  public class BillingService
  {
    private readonly HttpClient _httpClient = new HttpClient
    {
      Timeout = TimeSpan.FromSeconds(15)
    };

    public async Task<BillingOrderResult> CreateOrderAsync(string serverUrl, string token, string channel, int categoryId)
    {
      await Task.CompletedTask;
      return new BillingOrderResult
      {
        Success = false,
        Message = "微信/支付宝激活已停用，请使用卡密激活",
        Channel = channel
      };
    }

    public async Task<BillingOrderStatusResult> GetOrderStatusAsync(string serverUrl, string token, string orderNo)
    {
      var req = new HttpRequestMessage(HttpMethod.Get, $"{serverUrl.TrimEnd('/')}/api/billing/orderStatus?OrderNo={Uri.EscapeDataString(orderNo)}");
      req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
      var resp = await _httpClient.SendAsync(req);
      var text = await HttpJsonHelper.ReadTextAsync(resp);
      var data = HttpJsonHelper.DeserializeObject<BillingOrderStatusResponse>(text, "Billing.OrderStatus")
                 ?? new BillingOrderStatusResponse();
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
