using LTBLL.Services;
using LTBLL.Utils;
using Microsoft.Win32;
using System;
using System.IO;
using System.Net.Http;
using System.Threading.Tasks;
using System.Windows;

namespace LTControl.Views.Dashboard;

internal static class ReportSaveHelper
{
    private static readonly HttpClient HttpClient = new() { Timeout = TimeSpan.FromSeconds(30) };

    public static async Task SaveMonitorReportCsvAsync(
        Window? owner,
        MonitorBoardApiService api,
        string serverUrl,
        string token,
        int deviceId,
        int? sessionId,
        string suggestedName)
    {
        var dialog = new SaveFileDialog
        {
            Title = "保存报告",
            Filter = "CSV 文件 (*.csv)|*.csv|所有文件 (*.*)|*.*",
            FileName = $"{SanitizeFileName(suggestedName)}.csv",
            AddExtension = true,
            DefaultExt = ".csv",
            OverwritePrompt = true
        };

        if (dialog.ShowDialog(owner) != true)
        {
            return;
        }

        var exportUrl = api.ExportUri(serverUrl, token, deviceId, sessionId);
        var bytes = await HttpClient.GetByteArrayAsync(exportUrl);
        await File.WriteAllBytesAsync(dialog.FileName, bytes);
        Message.Show($"报告已保存：{dialog.FileName}");
    }

    private static string SanitizeFileName(string name)
    {
        var value = string.IsNullOrWhiteSpace(name) ? "report" : name.Trim();
        foreach (var c in Path.GetInvalidFileNameChars())
        {
            value = value.Replace(c, '_');
        }
        return value.Length > 80 ? value[..80] : value;
    }
}
