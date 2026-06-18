using Newtonsoft.Json;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;

namespace LTBLL.Services
{
  public class MembershipService
  {
    private readonly HttpClient _httpClient = new HttpClient
    {
      Timeout = TimeSpan.FromSeconds(15)
    };

    public async Task<MembershipStatusResult> GetStatusAsync(string serverUrl, string token)
    {
      var req = CreateRequest(HttpMethod.Get, serverUrl, "/api/membership/status", token);
      var resp = await _httpClient.SendAsync(req);
      var text = await HttpJsonHelper.ReadTextAsync(resp);
      var data = HttpJsonHelper.DeserializeObject<MembershipStatusResponse>(text, "Membership.Status")
                 ?? new MembershipStatusResponse();
      return data.Data ?? new MembershipStatusResult();
    }

    public async Task<MembershipActivationResult> ActivateCardAsync(string serverUrl, string token, string cardCode)
    {
      var req = CreateRequest(HttpMethod.Post, serverUrl, "/api/membership/activateCard", token);
      req.Content = new StringContent(JsonConvert.SerializeObject(new
      {
        CardCode = cardCode
      }), Encoding.UTF8, "application/json");
      var resp = await _httpClient.SendAsync(req);
      var text = await HttpJsonHelper.ReadTextAsync(resp);
      var data = HttpJsonHelper.DeserializeObject<MembershipActivationResponse>(text, "Membership.ActivateCard")
                 ?? new MembershipActivationResponse
                 {
                   Message = HttpJsonHelper.ExtractMessage(text, $"HTTP {(int)resp.StatusCode}")
                 };
      return new MembershipActivationResult
      {
        Success = resp.IsSuccessStatusCode && data.Success,
        Message = data.Message ?? string.Empty,
        ExpireAt = data.Data?.ExpireAt,
        DurationDays = data.Data?.DurationDays ?? 0
      };
    }

    public async Task<List<MembershipPlanItem>> GetPlansAsync(string serverUrl, string token)
    {
      var req = CreateRequest(HttpMethod.Get, serverUrl, "/api/membership/plans", token);
      var resp = await _httpClient.SendAsync(req);
      var text = await HttpJsonHelper.ReadTextAsync(resp);
      var data = HttpJsonHelper.DeserializeObject<MembershipPlansResponse>(text, "Membership.Plans")
                 ?? new MembershipPlansResponse();
      return data.Data ?? new List<MembershipPlanItem>();
    }

    public async Task<List<MembershipRecordItem>> GetRecordsAsync(string serverUrl, string token)
    {
      var req = CreateRequest(HttpMethod.Get, serverUrl, "/api/membership/records?page=1&per_page=20", token);
      var resp = await _httpClient.SendAsync(req);
      var text = await HttpJsonHelper.ReadTextAsync(resp);
      var data = HttpJsonHelper.DeserializeObject<MembershipRecordsResponse>(text, "Membership.Records")
                 ?? new MembershipRecordsResponse();
      return data.Data ?? new List<MembershipRecordItem>();
    }

    private static HttpRequestMessage CreateRequest(HttpMethod method, string serverUrl, string path, string token)
    {
      var req = new HttpRequestMessage(method, $"{serverUrl.TrimEnd('/')}{path}");
      req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
      return req;
    }
  }

  public class MembershipStatusResult
  {
    public bool IsActive { get; set; }
    public bool EverActivated { get; set; }
    public string? ExpireAt { get; set; }
  }

  public class MembershipActivationResult
  {
    public bool Success { get; set; }
    public string Message { get; set; } = string.Empty;
    public string? ExpireAt { get; set; }
    public int DurationDays { get; set; }
  }

  public class MembershipPlanItem
  {
    public int Id { get; set; }
    public string Name { get; set; } = string.Empty;
    public decimal AmountYuan { get; set; }
    public decimal PriceYuan { get; set; }
    public string DurationLabel { get; set; } = string.Empty;
    public int DurationDays { get; set; }
    public string Description { get; set; } = string.Empty;

    public string DisplayText => $"{Name} - ¥{(PriceYuan > 0 ? PriceYuan : AmountYuan):0.##}";
  }

  public class MembershipRecordItem
  {
    public string ActionLabel { get; set; } = string.Empty;
    public string EndDate { get; set; } = string.Empty;
    public string ActionTime { get; set; } = string.Empty;
    public decimal? AmountYuan { get; set; }
    public string PaymentChannelLabel { get; set; } = string.Empty;
    public string DisplayText => $"{ActionLabel} {EndDate} {ActionTime}";
  }

  internal class MembershipStatusResponse
  {
    public bool Success { get; set; }
    public MembershipStatusResult? Data { get; set; }
  }

  internal class MembershipActivationResponse
  {
    public bool Success { get; set; }
    public string? Message { get; set; }
    public MembershipActivationResult? Data { get; set; }
  }

  internal class MembershipPlansResponse
  {
    public bool Success { get; set; }
    public List<MembershipPlanItem>? Data { get; set; }
  }

  internal class MembershipRecordsResponse
  {
    public bool Success { get; set; }
    public List<MembershipRecordItem>? Data { get; set; }
  }
}
