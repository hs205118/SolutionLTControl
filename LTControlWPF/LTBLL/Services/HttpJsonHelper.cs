using LTBLL.Utils;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using System.Net.Http;

namespace LTBLL.Services
{
    internal static class HttpJsonHelper
    {
        public static async Task<string> ReadTextAsync(HttpResponseMessage response)
        {
            return await response.Content.ReadAsStringAsync();
        }

        public static T? DeserializeObject<T>(string text, string operation)
        {
            if (!LooksLikeJson(text))
            {
                LogWriter.W($"{operation}: non-json response body={Summarize(text)}");
                return default;
            }

            try
            {
                return JsonConvert.DeserializeObject<T>(text);
            }
            catch (JsonException ex)
            {
                LogWriter.W($"{operation}: json parse failed: {ex.Message}; body={Summarize(text)}");
                return default;
            }
        }

        public static JObject? ParseObject(string text, string operation)
        {
            if (!LooksLikeJson(text))
            {
                LogWriter.W($"{operation}: non-json response body={Summarize(text)}");
                return null;
            }

            try
            {
                return JObject.Parse(text);
            }
            catch (JsonException ex)
            {
                LogWriter.W($"{operation}: json parse failed: {ex.Message}; body={Summarize(text)}");
                return null;
            }
        }

        public static string ExtractMessage(string text, string fallback)
        {
            var jObj = ParseObject(text, "ExtractMessage");
            var message = jObj?["Message"]?.Value<string>() ?? jObj?["message"]?.Value<string>();
            return string.IsNullOrWhiteSpace(message) ? fallback : message!;
        }

        public static string Summarize(string text, int maxLength = 300)
        {
            var normalized = string.Join(" ", (text ?? string.Empty).Split(
                new[] { ' ', '\r', '\n', '\t' },
                StringSplitOptions.RemoveEmptyEntries));
            if (normalized.Length <= maxLength)
            {
                return normalized;
            }
            return normalized.Substring(0, maxLength) + "...";
        }

        private static bool LooksLikeJson(string text)
        {
            if (string.IsNullOrWhiteSpace(text))
            {
                return false;
            }
            var trimmed = text.TrimStart();
            return trimmed.StartsWith("{") || trimmed.StartsWith("[");
        }
    }
}
