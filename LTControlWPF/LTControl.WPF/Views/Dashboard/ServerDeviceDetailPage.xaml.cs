using LTBLL.Dashboard;
using LTBLL.Services;
using LTBLL.Utils;
using LiveChartsCore;
using LiveChartsCore.Defaults;
using LiveChartsCore.SkiaSharpView;
using LiveChartsCore.SkiaSharpView.Painting;
using SkiaSharp;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Diagnostics;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;

namespace LTControl.Views.Dashboard
{
    /// <summary>
    /// 服务器设备详情页 —— 显示设备摘要、历史曲线（LiveCharts）、历史记录表格、CSV 导出。
    /// </summary>
    public partial class ServerDeviceDetailPage : UserControl
    {
        private readonly MonitorBoardApiService _api;
        private readonly MonitorBoardApiService.MonitorDeviceItem _device;
        private int _currentPage = 1;
        private int _totalPages = 1;
        private int _perPage = 200;
        private bool _loading;
        private MonitorBoardApiService.MonitorMeasurementSessionItem? _activeMeasurement;

        public ObservableCollection<ISeries> ChartSeries { get; } = new();
        public Axis[] XAxes { get; set; } = CreateDefaultXAxes();
        public Axis[] YAxes { get; set; } = CreateDefaultYAxes();

        public ServerDeviceDetailPage(MonitorBoardApiService.MonitorDeviceItem device, MonitorBoardApiService api)
        {
            _device = device;
            _api = api;
            DataContext = this;
            InitializeComponent();
            Loaded += (_, _) =>
            {
                SetDeviceInfo();
                _ = LoadActiveMeasurementAsync();
                _ = LoadHistoryAsync();
            };
        }

        private void SetDeviceInfo()
        {
            txtDeviceTitle.Text = _device.Name;
            var online = _device.IsOnline ? "在线" : "离线";
            txtDeviceMeta.Text = $"{online} · {MapSourceType(_device.SourceType)} · 当前值: {_device.ShowValue ?? "--"}";
        }

        private async System.Threading.Tasks.Task LoadActiveMeasurementAsync()
        {
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                SetActiveMeasurement(null);
                return;
            }

            try
            {
                SetActiveMeasurement(await _api.ActiveMeasurementAsync(serverUrl, token, _device.DeviceId));
            }
            catch (Exception ex)
            {
                AppendMeasurementLog($"加载采集状态失败: {ex.Message}");
                SetActiveMeasurement(null);
            }
        }

        private async void StartMeasurement_Click(object sender, RoutedEventArgs e)
        {
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                Message.Show("请先登录");
                return;
            }

            rtbMeasurementLog.Document.Blocks.Clear();
            try
            {
                var session = await _api.StartMeasurementAsync(serverUrl, token, _device.DeviceId);
                if (session == null)
                {
                    Message.Show("开始采集失败");
                    return;
                }

                SetActiveMeasurement(session);
                AppendMeasurementLog("开始新的采集");
            }
            catch (Exception ex)
            {
                Message.Show($"开始采集失败: {ex.Message}");
            }
        }

        private async void StopMeasurement_Click(object sender, RoutedEventArgs e)
        {
            if (_activeMeasurement == null)
            {
                return;
            }
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                Message.Show("请先登录");
                return;
            }

            try
            {
                var paused = IsMeasurementPaused(_activeMeasurement);
                var session = paused
                    ? await _api.ResumeMeasurementAsync(serverUrl, token, _activeMeasurement.SessionId)
                    : await _api.PauseMeasurementAsync(serverUrl, token, _activeMeasurement.SessionId);
                if (session == null)
                {
                    Message.Show(paused ? "继续采集失败" : "暂停采集失败");
                    return;
                }

                SetActiveMeasurement(session);
                AppendMeasurementLog(paused ? "继续采集" : "暂停采集");
            }
            catch (Exception ex)
            {
                Message.Show($"采集操作失败: {ex.Message}");
            }
        }

        private async void FinishMeasurement_Click(object sender, RoutedEventArgs e)
        {
            if (_activeMeasurement == null)
            {
                return;
            }
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                Message.Show("请先登录");
                return;
            }

            var owner = Window.GetWindow(this);
            var reportName = ShowPrompt(owner, "保存采集报告", "请输入报告名称:");
            if (string.IsNullOrWhiteSpace(reportName))
            {
                return;
            }

            try
            {
                var finished = await _api.FinishMeasurementAsync(serverUrl, token, _activeMeasurement.SessionId);
                if (finished == null)
                {
                    Message.Show("结束采集失败");
                    return;
                }

                var saved = await _api.SaveMeasurementAsync(serverUrl, token, finished.SessionId, reportName.Trim());
                if (saved == null)
                {
                    Message.Show("保存采集报告失败");
                    return;
                }

                AppendMeasurementLog($"结束采集并保存报告: {reportName.Trim()}");
                SetActiveMeasurement(null);
                await LoadHistoryAsync();
            }
            catch (Exception ex)
            {
                Message.Show($"结束采集失败: {ex.Message}");
            }
        }

        private async void Reports_Click(object sender, RoutedEventArgs e)
        {
            await ShowReportsAsync();
        }

        private async System.Threading.Tasks.Task ShowReportsAsync()
        {
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                Message.Show("请先登录");
                return;
            }

            try
            {
                var reports = await _api.ReportsAsync(serverUrl, token, _device.DeviceId);
                var window = new Window
                {
                    Title = $"采集报告 - {_device.Name}",
                    Width = 620,
                    Height = 420,
                    Owner = Window.GetWindow(this),
                    WindowStartupLocation = WindowStartupLocation.CenterOwner,
                    ResizeMode = ResizeMode.CanResizeWithGrip
                };
                var grid = new DataGrid
                {
                    AutoGenerateColumns = false,
                    IsReadOnly = true,
                    Margin = new Thickness(12),
                    ItemsSource = reports
                };
                grid.Columns.Add(new DataGridTextColumn { Header = "报告名", Binding = new System.Windows.Data.Binding("ReportName"), Width = new DataGridLength(2, DataGridLengthUnitType.Star) });
                grid.Columns.Add(new DataGridTextColumn { Header = "开始时间", Binding = new System.Windows.Data.Binding("StartedAt"), Width = new DataGridLength(1.6, DataGridLengthUnitType.Star) });
                grid.Columns.Add(new DataGridTextColumn { Header = "结束时间", Binding = new System.Windows.Data.Binding("EndedAt"), Width = new DataGridLength(1.6, DataGridLengthUnitType.Star) });
                grid.Columns.Add(new DataGridTextColumn { Header = "采集数", Binding = new System.Windows.Data.Binding("PacketCount"), Width = new DataGridLength(80) });
                var root = new DockPanel();
                var actions = new StackPanel
                {
                    Orientation = Orientation.Horizontal,
                    HorizontalAlignment = HorizontalAlignment.Right,
                    Margin = new Thickness(12, 0, 12, 12)
                };
                var saveBtn = new Button { Content = "保存CSV", Width = 96, Height = 30 };
                saveBtn.Click += async (_, _) =>
                {
                    if (grid.SelectedItem is not MonitorBoardApiService.MonitorMeasurementSessionItem report)
                    {
                        Message.Show("请先选择一条报告");
                        return;
                    }
                    try
                    {
                        await ReportSaveHelper.SaveMonitorReportCsvAsync(
                            window,
                            _api,
                            serverUrl,
                            token,
                            _device.DeviceId,
                            report.SessionId,
                            report.ReportName ?? _device.Name);
                    }
                    catch (Exception ex)
                    {
                        Message.Show($"保存CSV失败: {ex.Message}");
                    }
                };
                actions.Children.Add(saveBtn);
                DockPanel.SetDock(actions, Dock.Bottom);
                root.Children.Add(actions);
                root.Children.Add(grid);
                window.Content = root;
                window.ShowDialog();
            }
            catch (Exception ex)
            {
                Message.Show($"加载采集报告失败: {ex.Message}");
            }
        }

        private void SetActiveMeasurement(MonitorBoardApiService.MonitorMeasurementSessionItem? session)
        {
            _activeMeasurement = session;
            var hasActive = session != null;
            btnMeasureStart.IsEnabled = !hasActive;
            btnMeasureStop.IsEnabled = hasActive;
            btnMeasureFinish.IsEnabled = hasActive;
            btnMeasureStop.Content = hasActive && IsMeasurementPaused(session) ? "继续" : "暂停";
            txtMeasurementStatus.Text = hasActive
                ? $"采集状态: {MapMeasurementStatus(session!.Status)} · {session.PacketCount} 条"
                : "采集状态: 未开始";
        }

        private static bool IsMeasurementPaused(MonitorBoardApiService.MonitorMeasurementSessionItem? session)
        {
            return string.Equals(session?.Status, "paused", StringComparison.OrdinalIgnoreCase)
                || string.Equals(session?.Status, "pause", StringComparison.OrdinalIgnoreCase);
        }

        private static string MapMeasurementStatus(string? status) => status?.ToLowerInvariant() switch
        {
            "running" or "active" => "进行中",
            "paused" or "pause" => "已暂停",
            "finished" or "ended" => "已结束",
            "saved" => "已保存",
            _ => status ?? "未知"
        };

        private void AppendMeasurementLog(string text)
        {
            rtbMeasurementLog.Document.Blocks.Add(new Paragraph(new Run($"[{DateTime.Now:HH:mm:ss}] {text}")));
            rtbMeasurementLog.ScrollToEnd();
        }

        private static bool TryGetServerAuth(out string serverUrl, out string token)
        {
            serverUrl = Config.Cfg.ServerUrl?.Trim() ?? string.Empty;
            token = Config.Cfg.UserToken?.Trim() ?? string.Empty;
            return !string.IsNullOrWhiteSpace(serverUrl) && !string.IsNullOrWhiteSpace(token);
        }

        private static string? ShowPrompt(Window? owner, string title, string message)
        {
            var window = new Window
            {
                Title = title,
                Width = 380,
                Height = 180,
                WindowStartupLocation = owner == null ? WindowStartupLocation.CenterScreen : WindowStartupLocation.CenterOwner,
                ResizeMode = ResizeMode.NoResize,
                WindowStyle = WindowStyle.ToolWindow
            };
            if (owner != null)
            {
                window.Owner = owner;
            }
            var panel = new StackPanel { Margin = new Thickness(16) };
            panel.Children.Add(new TextBlock { Text = message, FontSize = 13, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 0, 0, 10) });
            var textBox = new TextBox { Height = 30, FontSize = 14 };
            panel.Children.Add(textBox);
            var buttons = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 14, 0, 0) };
            string? result = null;
            var cancel = new Button { Content = "取消", Width = 76, Height = 28, Margin = new Thickness(0, 0, 8, 0) };
            cancel.Click += (_, _) => window.Close();
            var ok = new Button { Content = "确定", Width = 76, Height = 28 };
            ok.Style = (Style)Application.Current.FindResource("SolidButtonSuccess");
            ok.Click += (_, _) => { result = textBox.Text; window.Close(); };
            buttons.Children.Add(cancel);
            buttons.Children.Add(ok);
            panel.Children.Add(buttons);
            window.Content = panel;
            textBox.Focus();
            window.ShowDialog();
            return string.IsNullOrWhiteSpace(result) ? null : result;
        }

        // ── 历史数据加载 ─────────────────────────────────────────────

        private async System.Threading.Tasks.Task LoadHistoryAsync()
        {
            if (_loading) return;
            _loading = true;

            pnlHistoryLoading.Visibility = Visibility.Visible;
            pnlHistoryError.Visibility = Visibility.Collapsed;

            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
            {
                ShowHistoryError("请先登录");
                _loading = false;
                return;
            }

            try
            {
                var result = await _api.HistoryAsync(serverUrl, token,
                    _device.DeviceId, _currentPage, _perPage);

                if (result == null)
                {
                    ShowHistoryError("获取历史数据失败");
                    _loading = false;
                    return;
                }

                pnlHistoryLoading.Visibility = Visibility.Collapsed;

                _totalPages = result.Pages;
                _totalPages = _totalPages < 1 ? 1 : _totalPages;
                _currentPage = Math.Min(_currentPage, _totalPages);

                // 更新表格
                var displayHistory = result.Data
                    .Where(p => TryCreateChartPoint(p, out _, out _))
                    .ToList();
                dgHistory.ItemsSource = displayHistory;
                dgActivationRecords.ItemsSource = await _api.ActivationRecordsAsync(
                    serverUrl,
                    token,
                    _device.DeviceId);

                // 更新分页信息
                runCurrentPage.Text = _currentPage.ToString();
                runTotalPages.Text = _totalPages.ToString();
                runTotalItems.Text = result.Total.ToString();
                txtHistoryTotal.Text = $"（显示 {displayHistory.Count} / 共 {result.Total} 条）";

                // 更新图表
                RenderChart(result.ChartPoints);
            }
            catch (Exception ex)
            {
                ShowHistoryError($"加载失败: {ex.Message}");
            }
            finally
            {
                _loading = false;
            }
        }

        private void ShowHistoryError(string msg)
        {
            pnlHistoryLoading.Visibility = Visibility.Collapsed;
            pnlHistoryError.Visibility = Visibility.Visible;
            txtHistoryError.Text = msg;
        }

        // ── 图表渲染 ─────────────────────────────────────────────────

        private void RenderChart(List<MonitorBoardApiService.MonitorHistoryItem> points)
        {
            ChartSeries.Clear();

            points ??= new List<MonitorBoardApiService.MonitorHistoryItem>();
            if (points.Count < 1)
            {
                ResetChartToNoData();
                txtNoChartData.Visibility = Visibility.Visible;
                return;
            }

            txtNoChartData.Visibility = Visibility.Collapsed;

            // 过滤：排除时间解析失败、为空、或为 DateTime.MinValue 的无效点
            // DateTime.MinValue (Ticks=0) 会导致 LiveCharts 坐标轴减去 MinStep 后产生负 Ticks，触发 ArgumentOutOfRangeException
            var invalidMessages = new List<string>();
            var validPoints = new List<(MonitorBoardApiService.MonitorHistoryItem Point, DateTime Dt)>();
            foreach (var point in points)
            {
                if (!TryCreateChartPoint(point, out var dt, out var reason))
                {
                    invalidMessages.Add(reason);
                    continue;
                }

                validPoints.Add((point, dt));
            }

            validPoints = validPoints
                .OrderBy(x => x.Dt)
                .ToList();

            if (validPoints.Count < 1)
            {
                ResetChartToNoData();
                txtNoChartData.Visibility = Visibility.Visible;
                ShowInvalidChartDataNotice(invalidMessages);
                return;
            }

            var values = new ObservableCollection<DateTimePoint>();
            foreach (var x in validPoints)
            {
                values.Add(new DateTimePoint(x.Dt, x.Point.Value));
            }

            ChartSeries.Add(new LineSeries<DateTimePoint>
            {
                Values = values,
                GeometrySize = 0,
                LineSmoothness = 0,
                Stroke = new SolidColorPaint(new SKColor(59, 130, 246)) { StrokeThickness = 2.5f },
                Fill = null,
                Name = "监测值"
            });

            var minStep = TimeSpan.FromMinutes(1).Ticks;
            var minTicks = validPoints.First().Dt.Ticks;
            var maxTicks = validPoints.Last().Dt.Ticks;
            if (minTicks == maxTicks)
            {
                minTicks = Math.Max(DateTime.MinValue.Ticks, minTicks - minStep);
                maxTicks = Math.Min(DateTime.MaxValue.Ticks, maxTicks + minStep);
            }

            XAxes = new Axis[]
            {
                new Axis
                {
                    Labeler = FormatChartAxisLabel,
                    MinStep = minStep,
                    MinLimit = minTicks,
                    MaxLimit = maxTicks
                }
            };
            YAxes = new Axis[]
            {
                new Axis
                {
                    Name = "数值"
                }
            };

            // 触发绑定刷新
            chartHistory.Series = ChartSeries;
            chartHistory.XAxes = XAxes;
            chartHistory.YAxes = YAxes;
            ShowInvalidChartDataNotice(invalidMessages);
        }

        private void ResetChartToNoData()
        {
            ChartSeries.Clear();
            XAxes = CreateDefaultXAxes();
            YAxes = CreateDefaultYAxes();
            chartHistory.Series = ChartSeries;
            chartHistory.XAxes = XAxes;
            chartHistory.YAxes = YAxes;
        }

        private static Axis[] CreateDefaultXAxes()
        {
            return new[]
            {
                new Axis
                {
                    Labeler = FormatChartAxisLabel,
                    MinStep = TimeSpan.FromMinutes(1).Ticks
                }
            };
        }

        private static Axis[] CreateDefaultYAxes()
        {
            return new[]
            {
                new Axis
                {
                    Name = "Value"
                }
            };
        }

        private static bool TryCreateChartPoint(
            MonitorBoardApiService.MonitorHistoryItem? point,
            out DateTime dt,
            out string reason)
        {
            dt = default;
            reason = "空数据";
            if (point == null)
            {
                return false;
            }

            if (double.IsNaN(point.Value) || double.IsInfinity(point.Value))
            {
                reason = $"数值异常: {point.Value}";
                return false;
            }

            if (!TryParseChartTime(point.TimeIso, out dt))
            {
                reason = $"时间异常: {point.TimeIso ?? "(空)"}";
                return false;
            }

            return true;
        }

        private static bool TryParseChartTime(string? value, out DateTime dt)
        {
            dt = default;
            if (string.IsNullOrWhiteSpace(value))
            {
                return false;
            }

            if (DateTimeOffset.TryParse(value, out var dto))
            {
                dt = dto.LocalDateTime;
                return IsSafeChartTime(dt);
            }

            return DateTime.TryParse(value, out dt) && IsSafeChartTime(dt);
        }

        private static bool IsSafeChartTime(DateTime dt)
        {
            return dt.Ticks > DateTime.MinValue.Ticks
                && dt.Ticks < DateTime.MaxValue.Ticks;
        }

        private static string FormatChartAxisLabel(double value)
        {
            if (double.IsNaN(value) || double.IsInfinity(value))
            {
                return string.Empty;
            }

            var ticks = (long)Math.Round(value);
            if (ticks < DateTime.MinValue.Ticks || ticks > DateTime.MaxValue.Ticks)
            {
                return string.Empty;
            }

            return new DateTime(ticks).ToString("MM-dd\nHH:mm");
        }

        private void ShowInvalidChartDataNotice(IReadOnlyCollection<string> invalidMessages)
        {
            if (invalidMessages.Count < 1)
            {
                pnlHistoryError.Visibility = Visibility.Collapsed;
                return;
            }

            var sample = invalidMessages
                .Where(x => !string.IsNullOrWhiteSpace(x))
                .Take(3)
                .ToArray();
            var suffix = sample.Length > 0 ? $"：{string.Join("；", sample)}" : string.Empty;
            pnlHistoryError.Visibility = Visibility.Visible;
            txtHistoryError.Text = $"已忽略 {invalidMessages.Count} 条异常历史数据，其他数据继续显示{suffix}";
        }

        // ── 分页 ─────────────────────────────────────────────────────

        private void PrevPage_Click(object sender, RoutedEventArgs e)
        {
            if (_currentPage <= 1) return;
            _currentPage--;
            _ = LoadHistoryAsync();
        }

        private void NextPage_Click(object sender, RoutedEventArgs e)
        {
            if (_currentPage >= _totalPages) return;
            _currentPage++;
            _ = LoadHistoryAsync();
        }

        // ── 导出 CSV ─────────────────────────────────────────────────

        private void ExportCsv_Click(object sender, RoutedEventArgs e)
        {
            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
            {
                Message.Show("请先登录");
                return;
            }

            var exportUrl = _api.ExportUri(serverUrl, token, _device.DeviceId);
            try
            {
                Process.Start(new ProcessStartInfo
                {
                    FileName = exportUrl,
                    UseShellExecute = true
                });
            }
            catch (Exception ex)
            {
                Message.Show($"打开导出链接失败: {ex.Message}\n{exportUrl}");
            }
        }

        private async void SaveCsv_Click(object sender, RoutedEventArgs e)
        {
            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
            {
                Message.Show("请先登录");
                return;
            }

            try
            {
                await ReportSaveHelper.SaveMonitorReportCsvAsync(
                    Window.GetWindow(this),
                    _api,
                    serverUrl,
                    token,
                    _device.DeviceId,
                    null,
                    _device.Name);
            }
            catch (Exception ex)
            {
                Message.Show($"保存CSV失败: {ex.Message}");
            }
        }

        private void RefreshHistory_Click(object sender, RoutedEventArgs e)
        {
            _currentPage = 1;
            _ = LoadHistoryAsync();
        }

        // ── 辅助 ─────────────────────────────────────────────────────

        private static string MapSourceType(string? t) => t switch
        {
            "relay" => "中转设备",
            "manual" => "手动创建",
            _ when t?.StartsWith("wpf") == true => "WPF直连",
            _ => t ?? "未知"
        };
    }
}
