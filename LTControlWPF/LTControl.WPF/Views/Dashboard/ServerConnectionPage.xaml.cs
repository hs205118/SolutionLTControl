using LTBLL.Services;
using LTBLL.Utils;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace LTControl.Views.Dashboard
{
    /// <summary>
    /// WPF 原生"远程采集"页签 —— 通过 REST API 轮询服务器设备快照，<br/>
    /// 显示设备卡片（在线状态、实时值、操作按钮），支持设备详情查看。
    /// </summary>
    public partial class ServerConnectionPage : UserControl
    {
        private readonly MonitorBoardApiService _api = new();
        private readonly DispatcherTimer _timer = new();
        private int _refreshCountdown = 3;
        private bool _loading;

        private MonitorBoardApiService.MonitorSnapshotData? _snapshot;
        private List<MonitorBoardApiService.MonitorDeviceItem> Devices =>
            _snapshot?.Devices ?? new List<MonitorBoardApiService.MonitorDeviceItem>();

        public ServerConnectionPage()
        {
            InitializeComponent();
            _timer.Interval = TimeSpan.FromSeconds(1);
            _timer.Tick += Timer_Tick;
            Loaded += (_, _) => StartPolling();
            Unloaded += (_, _) => StopPolling();
        }

        // ── 简易输入框 ──────────────────────────────────────────────

        /// <summary>
        /// 弹出带文本框的简易输入框，返回用户输入内容；取消返回 null。
        /// </summary>
        private static string? ShowPrompt(Window owner, string title, string message)
        {
            var window = new Window
            {
                Title = title,
                Width = 400,
                Height = 200,
                Owner = owner,
                WindowStartupLocation = WindowStartupLocation.CenterOwner,
                ResizeMode = ResizeMode.NoResize,
                WindowStyle = WindowStyle.ToolWindow
            };

            var grid = new Grid { Margin = new Thickness(16) };
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            var msgBlock = new TextBlock
            {
                Text = message,
                FontSize = 13,
                Foreground = (SolidColorBrush)Application.Current.FindResource("Gray700"),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 0, 0, 10)
            };
            Grid.SetRow(msgBlock, 0);
            grid.Children.Add(msgBlock);

            var textBox = new TextBox
            {
                FontSize = 14,
                Height = 30,
                VerticalAlignment = VerticalAlignment.Top
            };
            Grid.SetRow(textBox, 1);
            grid.Children.Add(textBox);

            var btnPanel = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right,
                Margin = new Thickness(0, 12, 0, 0)
            };
            string? result = null;

            var cancelBtn = new Button { Content = "取消", Width = 80, Height = 30, Margin = new Thickness(0, 0, 8, 0) };
            cancelBtn.Click += (_, _) => { result = null; window.Close(); };
            btnPanel.Children.Add(cancelBtn);

            var okBtn = new Button { Content = "确定", Width = 80, Height = 30 };
            okBtn.Style = (Style)Application.Current.FindResource("SolidButtonSuccess");
            okBtn.Click += (_, _) => { result = textBox.Text; window.Close(); };
            btnPanel.Children.Add(okBtn);

            Grid.SetRow(btnPanel, 3);
            grid.Children.Add(btnPanel);

            window.Content = grid;
            textBox.Focus();
            window.ShowDialog();

            return string.IsNullOrWhiteSpace(result) ? null : result;
        }

        private static bool TryShowBindRelayDialog(Window owner, out string name, out string hardwareId)
        {
            name = string.Empty;
            hardwareId = string.Empty;
            var resultName = string.Empty;
            var resultHardwareId = string.Empty;

            var window = new Window
            {
                Title = "绑定中转设备",
                Width = 430,
                Height = 250,
                Owner = owner,
                WindowStartupLocation = WindowStartupLocation.CenterOwner,
                ResizeMode = ResizeMode.NoResize,
                WindowStyle = WindowStyle.ToolWindow
            };

            var grid = new Grid { Margin = new Thickness(16) };
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            var nameLabel = new TextBlock { Text = "配置名称", FontSize = 13, Margin = new Thickness(0, 0, 0, 6) };
            Grid.SetRow(nameLabel, 0);
            grid.Children.Add(nameLabel);

            var nameBox = new TextBox { Height = 32, FontSize = 14, Padding = new Thickness(8, 5, 8, 5) };
            Grid.SetRow(nameBox, 1);
            grid.Children.Add(nameBox);

            var hardwareLabel = new TextBlock { Text = "硬件ID", FontSize = 13, Margin = new Thickness(0, 12, 0, 6) };
            Grid.SetRow(hardwareLabel, 2);
            grid.Children.Add(hardwareLabel);

            var hardwareBox = new TextBox { Height = 32, FontSize = 14, Padding = new Thickness(8, 5, 8, 5) };
            Grid.SetRow(hardwareBox, 3);
            grid.Children.Add(hardwareBox);

            var bottom = new DockPanel { Margin = new Thickness(0, 14, 0, 0) };
            var error = new TextBlock
            {
                Foreground = (SolidColorBrush)Application.Current.FindResource("DangerBrush"),
                FontSize = 12,
                VerticalAlignment = VerticalAlignment.Center
            };
            bottom.Children.Add(error);

            var buttons = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right
            };
            DockPanel.SetDock(buttons, Dock.Right);

            var cancelBtn = new Button { Content = "取消", Width = 78, Height = 30, Margin = new Thickness(0, 0, 8, 0), IsCancel = true };
            cancelBtn.Click += (_, _) => window.Close();
            buttons.Children.Add(cancelBtn);

            var okBtn = new Button { Content = "绑定", Width = 78, Height = 30, IsDefault = true };
            okBtn.Style = (Style)Application.Current.FindResource("SolidButtonSuccess");
            okBtn.Click += (_, _) =>
            {
                var inputName = nameBox.Text.Trim();
                var inputHardwareId = hardwareBox.Text.Trim();
                if (string.IsNullOrWhiteSpace(inputName) || string.IsNullOrWhiteSpace(inputHardwareId))
                {
                    error.Text = "请输入配置名称和硬件ID";
                    return;
                }

                resultName = inputName;
                resultHardwareId = inputHardwareId;
                window.DialogResult = true;
                window.Close();
            };
            buttons.Children.Add(okBtn);
            bottom.Children.Add(buttons);

            Grid.SetRow(bottom, 4);
            grid.Children.Add(bottom);

            window.Content = grid;
            nameBox.Focus();
            if (window.ShowDialog() != true)
            {
                return false;
            }

            name = resultName;
            hardwareId = resultHardwareId;
            return true;
        }

        private void StartPolling()
        {
            StopPolling();
            if (!Config.Cfg.EnableDataSync)
            {
                ShowSyncDisabled();
                return;
            }
            _timer.Start();
            _ = ReloadAsync(silent: true);
        }

        private void StopPolling()
        {
            _timer.Stop();
        }

        // ── 定时器 （1 秒走一格，到 0 时拉数据） ──────────────────

        private void Timer_Tick(object? sender, EventArgs e)
        {
            var next = _refreshCountdown - 1;
            if (next <= 0)
            {
                _refreshCountdown = 3;
                _ = ReloadAsync(silent: true);
            }
            else
            {
                _refreshCountdown = next;
            }
            txtCountdown.Text = _refreshCountdown.ToString();
            txtRefreshHint.Text = $"{_refreshCountdown}秒后自动刷新";
        }

        // ── 数据加载 ─────────────────────────────────────────────────

        private async System.Threading.Tasks.Task ReloadAsync(bool silent = false)
        {
            if (_loading && silent) return;
            if (!Config.Cfg.EnableDataSync)
            {
                ShowSyncDisabled();
                return;
            }
            if (!silent)
            {
                pnlLoading.Visibility = Visibility.Visible;
                pnlEmpty.Visibility = Visibility.Collapsed;
                pnlError.Visibility = Visibility.Collapsed;
            }

            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
            {
                ShowError("请先登录");
                return;
            }

            _loading = true;
            try
            {
                var snapshot = await _api.SnapshotAsync(serverUrl, token);
                if (snapshot == null)
                {
                    ShowError("无法获取远程采集设备，检查网络或服务器");
                    return;
                }

                _snapshot = snapshot;
                pnlError.Visibility = Visibility.Collapsed;
                pnlLoading.Visibility = Visibility.Collapsed;
                _refreshCountdown = 3;
                txtCountdown.Text = "3";
                txtRefreshHint.Text = $"{_refreshCountdown}秒后自动刷新";

                // 更新时间戳
                txtServerTime.Text = snapshot.ServerTime != null
                    ? $"服务器时间: {FormatIsoTime(snapshot.ServerTime)}"
                    : "";

                // 连接状态
                txtStatus.Text = $"已连接 · {snapshot.Devices.Count} 台远程采集设备";

                RenderDeviceCards(snapshot.Devices);
            }
            catch (Exception ex)
            {
                ShowError($"加载失败: {ex.Message}");
            }
            finally
            {
                _loading = false;
                if (!silent)
                {
                    pnlLoading.Visibility = Visibility.Collapsed;
                }
            }
        }

        // ── 设备卡片渲染 ─────────────────────────────────────────────

        private static readonly SolidColorBrush OnlineGreen = new(Color.FromRgb(34, 197, 94));
        private static readonly SolidColorBrush OfflineGray = new(Color.FromRgb(148, 163, 184));
        private static readonly SolidColorBrush CardBg = (SolidColorBrush)Application.Current.FindResource("CardBgBrush");
        private static readonly SolidColorBrush Gray200 = (SolidColorBrush)Application.Current.FindResource("Gray200");
        private static readonly SolidColorBrush Gray400 = (SolidColorBrush)Application.Current.FindResource("Gray400");
        private static readonly SolidColorBrush Gray500 = (SolidColorBrush)Application.Current.FindResource("Gray500");
        private static readonly SolidColorBrush Gray600 = (SolidColorBrush)Application.Current.FindResource("Gray600");
        private static readonly SolidColorBrush Gray800 = (SolidColorBrush)Application.Current.FindResource("Gray800");
        private static readonly SolidColorBrush PrimaryBrush = (SolidColorBrush)Application.Current.FindResource("PrimaryBrush");
        private static readonly SolidColorBrush DangerBrush = (SolidColorBrush)Application.Current.FindResource("DangerBrush");
        private static readonly SolidColorBrush WarningBrush = (SolidColorBrush)Application.Current.FindResource("WarningBrush");

        private void RenderDeviceCards(List<MonitorBoardApiService.MonitorDeviceItem> devices)
        {
            pnlDevices.Children.Clear();
            if (devices.Count == 0)
            {
                pnlEmpty.Visibility = Visibility.Visible;
                return;
            }
            pnlEmpty.Visibility = Visibility.Collapsed;

            foreach (var device in devices)
            {
                var card = CreateDeviceCard(device);
                pnlDevices.Children.Add(card);
            }
        }

        private FrameworkElement CreateDeviceCard(MonitorBoardApiService.MonitorDeviceItem device)
        {
            var online = device.IsOnline;
            var isActivated = device.Activation?.IsActive == true;
            var isOwner = device.IsOwner;

            // 外层 Border
            var cardBorder = new Border
            {
                CornerRadius = new CornerRadius(10),
                Background = CardBg,
                BorderBrush = Gray200,
                BorderThickness = new Thickness(1),
                Padding = new Thickness(14),
                Margin = new Thickness(0, 0, 0, 10),
                Tag = device
            };

            // 点击查看详情
            cardBorder.MouseLeftButtonDown += (_, _) => OpenDeviceDetail(device);

            var mainStack = new StackPanel();

            // 头部：名称 + 操作按钮
            var headerDock = new DockPanel { Margin = new Thickness(0, 0, 0, 6) };
            // 右侧操作按钮
            var actionStack = new StackPanel { Orientation = Orientation.Horizontal };
            actionStack.Children.Add(CreatePopupButton(device));

            DockPanel.SetDock(actionStack, Dock.Right);
            headerDock.Children.Add(actionStack);

            // 设备名称
            var nameBlock = new TextBlock
            {
                Text = device.Name,
                FontSize = 16,
                FontWeight = FontWeights.SemiBold,
                Foreground = Gray800,
                TextTrimming = TextTrimming.CharacterEllipsis,
                VerticalAlignment = VerticalAlignment.Center
            };
            headerDock.Children.Add(nameBlock);
            mainStack.Children.Add(headerDock);

            // 在线状态徽章
            var statusBadge = new Border
            {
                CornerRadius = new CornerRadius(6),
                Padding = new Thickness(8, 3, 8, 3),
                HorizontalAlignment = HorizontalAlignment.Left,
                Margin = new Thickness(0, 0, 0, 8),
                Background = online
                    ? new SolidColorBrush(Color.FromRgb(20, 83, 45))
                    : new SolidColorBrush(Color.FromRgb(51, 65, 85))
            };
            statusBadge.Child = new StackPanel { Orientation = Orientation.Horizontal };
            var dot = new Ellipse
            {
                Width = 8, Height = 8,
                Fill = online ? OnlineGreen : OfflineGray,
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(0, 0, 6, 0),
                Visibility = online ? Visibility.Visible : Visibility.Collapsed
            };
            ((StackPanel)statusBadge.Child).Children.Add(dot);
            var statusText = new TextBlock
            {
                Text = online ? "在线" : "离线",
                FontSize = 11,
                FontWeight = FontWeights.Medium,
                VerticalAlignment = VerticalAlignment.Center,
                Foreground = online
                    ? new SolidColorBrush(Color.FromRgb(134, 239, 172))
                    : new SolidColorBrush(Color.FromRgb(148, 163, 184))
            };
            ((StackPanel)statusBadge.Child).Children.Add(statusText);
            mainStack.Children.Add(statusBadge);

            // 实时值显示区
            var valueBorder = new Border
            {
                Background = (SolidColorBrush)Application.Current.FindResource("Gray50"),
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(10, 10, 10, 8),
                Margin = new Thickness(0, 0, 0, 8)
            };
            var valueGrid = new Grid();
            valueGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            valueGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            valueGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            valueGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            valueGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            // 实时值 (大号)
            var showValue = device.ShowValue ?? "--";
            var liveValueBlock = new TextBlock
            {
                Text = showValue,
                FontSize = 28,
                FontWeight = FontWeights.Medium,
                Foreground = Gray800,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 0, 0, 4)
            };
            Grid.SetRow(liveValueBlock, 0);
            Grid.SetColumn(liveValueBlock, 0);
            Grid.SetColumnSpan(liveValueBlock, 2);
            valueGrid.Children.Add(liveValueBlock);

            // 标签行
            var labelText = new TextBlock
            {
                Text = "实时值",
                FontSize = 11,
                Foreground = Gray500,
                HorizontalAlignment = HorizontalAlignment.Center
            };
            Grid.SetRow(labelText, 1);
            Grid.SetColumn(labelText, 0);
            Grid.SetColumnSpan(labelText, 2);
            valueGrid.Children.Add(labelText);

            // 指标网格
            var metricsGrid = new Grid { Margin = new Thickness(0, 8, 0, 4) };
            metricsGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            metricsGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            metricsGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            metricsGrid.Children.Add(CreateMetricCell("累计包数", $"{device.TotalPackets}", true));
            metricsGrid.Children.Add(CreateMetricCell("来源类型", MapSourceType(device.SourceType), false));
            metricsGrid.Children.Add(CreateMetricCell("最近数据", FormatLastDataTime(device.LastDataTime), true));

            Grid.SetRow(metricsGrid, 2);
            Grid.SetColumn(metricsGrid, 0);
            Grid.SetColumnSpan(metricsGrid, 2);
            valueGrid.Children.Add(metricsGrid);
            GetMetricCellByIndex(metricsGrid, 0).Margin = new Thickness(0, 0, 4, 0);
            GetMetricCellByIndex(metricsGrid, 1).Margin = new Thickness(2, 0, 2, 0);
            GetMetricCellByIndex(metricsGrid, 2).Margin = new Thickness(4, 0, 0, 0);

            valueBorder.Child = valueGrid;
            mainStack.Children.Add(valueBorder);

            mainStack.Children.Add(CreateCollectionActionBar(device, isActivated));

            var bluetoothInfoStack = new StackPanel();
            bluetoothInfoStack.Children.Add(new TextBlock
            {
                Text = $"蓝牙名: {device.Name}",
                FontSize = 11,
                Foreground = Gray400,
                TextTrimming = TextTrimming.CharacterEllipsis
            });
            bluetoothInfoStack.Children.Add(new TextBlock
            {
                Text = $"MAC: {(string.IsNullOrWhiteSpace(device.HardwareId) ? device.BusinessDeviceId : device.HardwareId)}",
                FontSize = 11,
                Foreground = Gray400,
                TextTrimming = TextTrimming.CharacterEllipsis,
                Margin = new Thickness(0, 2, 0, 0)
            });
            mainStack.Children.Add(bluetoothInfoStack);

            cardBorder.Child = mainStack;
            return cardBorder;
        }

        private FrameworkElement CreateCollectionActionBar(MonitorBoardApiService.MonitorDeviceItem device, bool isActivated)
        {
            var active = device.ActiveMeasurement;
            var hasActive = active != null;
            var paused = IsMeasurementPaused(active);

            var wrap = new WrapPanel
            {
                Margin = new Thickness(0, 0, 0, 8)
            };

            if (!hasActive)
            {
                wrap.Children.Add(CreateCollectionButton(
                    "开始采集",
                    PrimaryBrush,
                    (_, e) =>
                    {
                        e.Handled = true;
                        _ = StartRemoteCollectionAsync(device, isActivated);
                    },
                    enabled: device.CanMeasure));
            }
            else
            {
                wrap.Children.Add(CreateCollectionButton(
                    paused ? "继续" : "暂停",
                    paused ? PrimaryBrush : WarningBrush,
                    (_, e) =>
                    {
                        e.Handled = true;
                        _ = ToggleRemoteCollectionAsync(device, paused);
                    },
                    enabled: device.CanMeasure));

                wrap.Children.Add(CreateCollectionButton(
                    "结束",
                    DangerBrush,
                    (_, e) =>
                    {
                        e.Handled = true;
                        _ = FinishRemoteCollectionAsync(device);
                    },
                    enabled: device.CanMeasure));
            }

            wrap.Children.Add(CreateCollectionButton(
                "报告",
                Gray600,
                (_, e) =>
                {
                    e.Handled = true;
                    _ = ShowDeviceReportsAsync(device);
                }));

            if (hasActive)
            {
                wrap.Children.Add(new TextBlock
                {
                    Text = $"采集状态: {MapMeasurementStatus(active!.Status)} · {active.PacketCount} 条",
                    FontSize = 11,
                    Foreground = Gray500,
                    VerticalAlignment = VerticalAlignment.Center,
                    Margin = new Thickness(4, 4, 0, 0)
                });
            }
            else if (!isActivated)
            {
                wrap.Children.Add(new TextBlock
                {
                    Text = "需激活后采集",
                    FontSize = 11,
                    Foreground = WarningBrush,
                    VerticalAlignment = VerticalAlignment.Center,
                    Margin = new Thickness(4, 4, 0, 0)
                });
            }

            return wrap;
        }

        private static Button CreateCollectionButton(
            string text,
            Brush foreground,
            RoutedEventHandler onClick,
            bool enabled = true)
        {
            var btn = new Button
            {
                Content = text,
                FontSize = 11,
                Height = 28,
                Padding = new Thickness(10, 0, 10, 0),
                Margin = new Thickness(0, 0, 6, 4),
                Background = (SolidColorBrush)Application.Current.FindResource("Gray100"),
                BorderBrush = Gray200,
                BorderThickness = new Thickness(1),
                Foreground = foreground,
                Cursor = System.Windows.Input.Cursors.Hand,
                IsEnabled = enabled
            };
            btn.Click += onClick;
            return btn;
        }

        private static Border CreateMetricCell(string label, string value, bool emphasized)
        {
            var border = new Border
            {
                CornerRadius = new CornerRadius(8),
                Background = (SolidColorBrush)Application.Current.FindResource("Gray100"),
                Padding = new Thickness(8, 6, 8, 4)
            };
            var stack = new StackPanel();
            var labelBlock = new TextBlock
            {
                Text = label,
                FontSize = 10,
                Foreground = Gray500,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            stack.Children.Add(labelBlock);
            var valueBlock = new TextBlock
            {
                Text = value,
                FontSize = emphasized ? 13 : 12,
                FontWeight = emphasized ? FontWeights.Bold : FontWeights.Medium,
                Foreground = Gray800,
                TextTrimming = TextTrimming.CharacterEllipsis,
                Margin = new Thickness(0, 2, 0, 0)
            };
            stack.Children.Add(valueBlock);
            border.Child = stack;
            return border;
        }

        private static Border GetMetricCellByIndex(Grid grid, int index)
        {
            return (Border)grid.Children[index];
        }

        // ── 弹出操作菜单 ─────────────────────────────────────────────

        private Button CreatePopupButton(MonitorBoardApiService.MonitorDeviceItem device)
        {
            var btn = new Button
            {
                Content = "操作 ▼",
                FontSize = 11,
                Padding = new Thickness(8, 4, 8, 4),
                MinHeight = 26,
                Background = (SolidColorBrush)Application.Current.FindResource("Gray100"),
                BorderBrush = Gray200,
                BorderThickness = new Thickness(1),
                Cursor = System.Windows.Input.Cursors.Hand
            };

            btn.Click += (_, _) =>
            {
                var menu = new System.Windows.Controls.ContextMenu();

                var detailItem = new MenuItem { Header = "查看详情/历史" };
                detailItem.Click += (_, _) => OpenDeviceDetail(device);
                menu.Items.Add(detailItem);

                menu.Items.Add(new Separator());

                if (!device.Activation?.IsActive == true)
                {
                    var activateItem = new MenuItem { Header = "激活设备", Foreground = PrimaryBrush };
                    activateItem.Click += (_, _) => _ = ActivateDeviceAsync(device);
                    menu.Items.Add(activateItem);
                }
                else
                {
                    var renewItem = new MenuItem { Header = "续期激活" };
                    renewItem.Click += (_, _) => _ = ActivateDeviceAsync(device);
                    menu.Items.Add(renewItem);
                }

                if (device.IsOwner)
                {
                    var shareItem = new MenuItem { Header = "共享给其他用户" };
                    shareItem.Click += (_, _) => _ = ShareSingleDeviceAsync(device);
                    menu.Items.Add(shareItem);
                }

                menu.Items.Add(new Separator());

                var unbindItem = new MenuItem { Header = "解绑设备", Foreground = DangerBrush };
                unbindItem.Click += (_, _) => _ = UnbindDeviceAsync(device);
                menu.Items.Add(unbindItem);

                menu.IsOpen = true;
            };

            return btn;
        }

        // ── 设备操作 ─────────────────────────────────────────────────

        private async System.Threading.Tasks.Task StartRemoteCollectionAsync(
            MonitorBoardApiService.MonitorDeviceItem device,
            bool isActivated)
        {
            if (!isActivated)
            {
                Message.Show("请先激活该设备，再开始远程采集");
                return;
            }
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                Message.Show("请先登录");
                return;
            }

            try
            {
                var session = await _api.StartMeasurementAsync(serverUrl, token, device.DeviceId);
                if (session == null)
                {
                    Message.Show("开始远程采集失败");
                    return;
                }
                await ReloadAsync();
            }
            catch (Exception ex)
            {
                Message.Show($"开始远程采集失败: {ex.Message}");
            }
        }

        private async System.Threading.Tasks.Task ToggleRemoteCollectionAsync(
            MonitorBoardApiService.MonitorDeviceItem device,
            bool currentlyPaused)
        {
            var active = device.ActiveMeasurement;
            if (active == null)
            {
                await ReloadAsync();
                return;
            }
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                Message.Show("请先登录");
                return;
            }

            try
            {
                var session = currentlyPaused
                    ? await _api.ResumeMeasurementAsync(serverUrl, token, active.SessionId)
                    : await _api.PauseMeasurementAsync(serverUrl, token, active.SessionId);
                if (session == null)
                {
                    Message.Show(currentlyPaused ? "继续远程采集失败" : "暂停远程采集失败");
                    return;
                }
                await ReloadAsync();
            }
            catch (Exception ex)
            {
                Message.Show($"远程采集操作失败: {ex.Message}");
            }
        }

        private async System.Threading.Tasks.Task FinishRemoteCollectionAsync(MonitorBoardApiService.MonitorDeviceItem device)
        {
            var active = device.ActiveMeasurement;
            if (active == null)
            {
                await ReloadAsync();
                return;
            }
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                Message.Show("请先登录");
                return;
            }

            try
            {
                var finished = await _api.FinishMeasurementAsync(serverUrl, token, active.SessionId);
                if (finished == null)
                {
                    Message.Show("结束远程采集失败");
                    return;
                }

                var action = MessageBox.Show(
                    Window.GetWindow(this)!,
                    "远程采集已结束，是否保存为采集报告？\n选择“否”将丢弃本次采集。",
                    "保存采集报告",
                    MessageBoxButton.YesNoCancel,
                    MessageBoxImage.Question);

                if (action == MessageBoxResult.Yes)
                {
                    var reportName = ShowPrompt(Window.GetWindow(this)!, "保存采集报告", "请输入报告名称:");
                    if (!string.IsNullOrWhiteSpace(reportName))
                    {
                        var saved = await _api.SaveMeasurementAsync(serverUrl, token, finished.SessionId, reportName.Trim());
                        if (saved == null)
                        {
                            Message.Show("保存采集报告失败");
                            return;
                        }
                    }
                }
                else if (action == MessageBoxResult.No)
                {
                    await _api.DiscardMeasurementAsync(serverUrl, token, finished.SessionId);
                }

                await ReloadAsync();
            }
            catch (Exception ex)
            {
                Message.Show($"结束远程采集失败: {ex.Message}");
            }
        }

        private async System.Threading.Tasks.Task ShowDeviceReportsAsync(MonitorBoardApiService.MonitorDeviceItem device)
        {
            if (!TryGetServerAuth(out var serverUrl, out var token))
            {
                Message.Show("请先登录");
                return;
            }

            try
            {
                var reports = await _api.ReportsAsync(serverUrl, token, device.DeviceId);
                var window = new Window
                {
                    Title = $"采集报告 - {device.Name}",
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
                            device.DeviceId,
                            report.SessionId,
                            report.ReportName ?? device.Name);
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

        private async System.Threading.Tasks.Task ActivateDeviceAsync(MonitorBoardApiService.MonitorDeviceItem device)
        {
            var needsCode = device.Activation?.ActivationCodeEnabled == true;
            string? cardCode = null;

            if (needsCode)
            {
                cardCode = ShowPrompt(Window.GetWindow(this)!, "激活设备",
                    $"请输入「{device.Name}」的激活码:");
                if (cardCode == null) return;
            }
            else
            {
                var result = MessageBox.Show(Window.GetWindow(this)!,
                    "当前服务器允许免费激活，将为设备延长服务期。", "确认激活",
                    MessageBoxButton.OKCancel, MessageBoxImage.Information);
                if (result != MessageBoxResult.OK) return;
            }

            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token)) return;

            try
            {
                var msg = await _api.ActivateAsync(serverUrl, token, device.BusinessDeviceId, cardCode ?? "");
                Message.Show(msg);
                await ReloadAsync();
            }
            catch (Exception ex)
            {
                Message.Show($"激活失败: {ex.Message}");
            }
        }

        private async System.Threading.Tasks.Task ShareSingleDeviceAsync(MonitorBoardApiService.MonitorDeviceItem device)
        {
            var toLogin = ShowPrompt(Window.GetWindow(this)!, "共享设备",
                $"将「{device.Name}」共享给哪个账号（登录名）?");
            if (string.IsNullOrWhiteSpace(toLogin)) return;

            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token)) return;

            try
            {
                var msg = await _api.ShareAsync(serverUrl, token,
                    new List<int> { device.DeviceId }, toLogin.Trim());
                Message.Show(msg);
            }
            catch (Exception ex)
            {
                Message.Show($"共享失败: {ex.Message}");
            }
        }

        private async System.Threading.Tasks.Task UnbindDeviceAsync(MonitorBoardApiService.MonitorDeviceItem device)
        {
            var result = MessageBox.Show(Window.GetWindow(this)!,
                $"确定要解绑设备「{device.Name}」吗？\n解绑会清空该设备服务器历史数据，请确认。",
                "确认解绑", MessageBoxButton.YesNo, MessageBoxImage.Warning);
            if (result != MessageBoxResult.Yes) return;

            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token)) return;

            try
            {
                var msg = await _api.UnbindAsync(serverUrl, token, device.BindingId);
                Message.Show(msg);
                await ReloadAsync();
            }
            catch (Exception ex)
            {
                Message.Show($"解绑失败: {ex.Message}");
            }
        }

        private void OpenDeviceDetail(MonitorBoardApiService.MonitorDeviceItem device)
        {
            var detailPage = new ServerDeviceDetailPage(device, _api);
            // 以 dialog 形式打开
            var window = new Window
            {
                Title = $"设备详情 - {device.Name}",
                Width = 800,
                Height = 650,
                MinWidth = 600,
                MinHeight = 450,
                Owner = Window.GetWindow(this),
                WindowStartupLocation = WindowStartupLocation.CenterOwner,
                Content = detailPage,
                ResizeMode = ResizeMode.CanResizeWithGrip
            };
            window.ShowDialog();
            // 详情页关闭后刷新数据
            _ = ReloadAsync(silent: true);
        }

        // ── 工具栏按钮 ───────────────────────────────────────────────

        private void Refresh_Click(object sender, RoutedEventArgs e)
        {
            if (Config.Cfg.EnableDataSync && !_timer.IsEnabled)
            {
                _timer.Start();
            }
            _ = ReloadAsync();
        }

        private async void BindRelay_Click(object sender, RoutedEventArgs e)
        {
            if (!TryShowBindRelayDialog(Window.GetWindow(this)!, out var name, out var hardwareId))
            {
                return;
            }

            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
            {
                Message.Show("请先登录");
                return;
            }

            if (sender is Button btn)
            {
                btn.IsEnabled = false;
            }
            try
            {
                await BindRelayCoreAsync(serverUrl, token, hardwareId, name);
            }
            finally
            {
                if (sender is Button btnTemp)
                {
                    btnTemp.IsEnabled = true;
                }
            }
        }

        private async System.Threading.Tasks.Task BindRelayCoreAsync(string serverUrl, string token, string hardwareId, string name)
        {
            try
            {
                var msg = await _api.BindRelayAsync(serverUrl, token, hardwareId, name);
                Message.Show($"{msg}\n请在该设备上执行“激活设备”后再接收数据。");
                await ReloadAsync();
            }
            catch (Exception ex)
            {
                Message.Show($"绑定失败: {ex.Message}");
            }
        }

        private void ShareDevice_Click(object sender, RoutedEventArgs e)
        {
            var shareable = Devices.Where(d => d.IsOwner).ToList();
            if (shareable.Count == 0)
            {
                Message.Show("没有可共享的设备（只有设备所有者才能共享）");
                return;
            }

            var toLogin = ShowPrompt(Window.GetWindow(this)!, "共享设备",
                $"可共享设备: {string.Join(", ", shareable.Select(d => d.Name))}\n请输入接收账号登录名:");
            if (string.IsNullOrWhiteSpace(toLogin)) return;

            var deviceIds = shareable.Select(d => d.DeviceId).ToList();

            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token)) return;

            _ = ShareCoreAsync(serverUrl, token, deviceIds, toLogin.Trim());
        }

        private async System.Threading.Tasks.Task ShareCoreAsync(string serverUrl, string token, List<int> deviceIds, string toLogin)
        {
            try
            {
                var msg = await _api.ShareAsync(serverUrl, token, deviceIds, toLogin);
                Message.Show(msg);
            }
            catch (Exception ex)
            {
                Message.Show($"共享失败: {ex.Message}");
            }
        }

        private void ShowInvitations_Click(object sender, RoutedEventArgs e)
        {
            _ = ShowInvitationsAsync();
        }

        private async System.Threading.Tasks.Task ShowInvitationsAsync()
        {
            var serverUrl = Config.Cfg.ServerUrl?.Trim();
            var token = Config.Cfg.UserToken?.Trim();
            if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token)) return;

            try
            {
                var invitations = await _api.InvitationsAsync(serverUrl, token);
                if (invitations.Count == 0)
                {
                    Message.Show("暂无共享邀请");
                    return;
                }

                // 在对话框中显示共享邀请列表
                var inviteWindow = new Window
                {
                    Title = "共享邀请",
                    Width = 500,
                    Height = 400,
                    Owner = Window.GetWindow(this),
                    WindowStartupLocation = WindowStartupLocation.CenterOwner,
                    ResizeMode = ResizeMode.CanResizeWithGrip
                };

                var grid = new Grid();
                grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
                grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

                var scrollViewer = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
                var inviteStack = new StackPanel { Margin = new Thickness(16) };

                foreach (var inv in invitations)
                {
                    var pending = string.Equals(inv.Status, "pending", StringComparison.OrdinalIgnoreCase);
                    var inviteCard = new Border
                    {
                        CornerRadius = new CornerRadius(8),
                        Background = (SolidColorBrush)Application.Current.FindResource("Gray50"),
                        BorderBrush = Gray200,
                        BorderThickness = new Thickness(1),
                        Padding = new Thickness(12),
                        Margin = new Thickness(0, 0, 0, 8)
                    };
                    var cardStack = new StackPanel();
                    cardStack.Children.Add(new TextBlock
                    {
                        Text = $"设备: {inv.DeviceName ?? "-"}",
                        FontWeight = FontWeights.SemiBold,
                        FontSize = 13,
                        Foreground = Gray800
                    });
                    cardStack.Children.Add(new TextBlock
                    {
                        Text = $"来自: {inv.FromLoginName ?? "-"}  状态: {inv.Status}  时间: {inv.Time ?? "-"}",
                        FontSize = 11,
                        Foreground = Gray500,
                        Margin = new Thickness(0, 4, 0, 0)
                    });

                    if (pending)
                    {
                        var btnStack = new StackPanel
                        { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 6, 0, 0) };
                        var acceptBtn = new Button
                        {
                            Content = "接受",
                            FontSize = 12,
                            Height = 28,
                            Padding = new Thickness(10, 0, 10, 0),
                            Margin = new Thickness(0, 0, 8, 0)
                        };
                        acceptBtn.Style = (Style)Application.Current.FindResource("SolidButtonSuccess");
                        acceptBtn.Click += async (_, _) =>
                        {
                            var msg = await _api.InvitationActionAsync(serverUrl, token, inv.InviteId, "accept");
                            Message.Show(msg);
                            inviteWindow.Close();
                            await ReloadAsync();
                        };
                        btnStack.Children.Add(acceptBtn);

                        var rejectBtn = new Button
                        {
                            Content = "拒绝",
                            FontSize = 12,
                            Height = 28,
                            Padding = new Thickness(10, 0, 10, 0)
                        };
                        rejectBtn.Style = (Style)Application.Current.FindResource("SolidButtonDanger");
                        rejectBtn.Click += async (_, _) =>
                        {
                            var msg = await _api.InvitationActionAsync(serverUrl, token, inv.InviteId, "reject");
                            Message.Show(msg);
                            inviteWindow.Close();
                            await ReloadAsync();
                        };
                        btnStack.Children.Add(rejectBtn);
                        cardStack.Children.Add(btnStack);
                    }

                    inviteCard.Child = cardStack;
                    inviteStack.Children.Add(inviteCard);
                }

                scrollViewer.Content = inviteStack;
                Grid.SetRow(scrollViewer, 0);
                grid.Children.Add(scrollViewer);

                var closePanel = new StackPanel
                {
                    Orientation = Orientation.Horizontal,
                    HorizontalAlignment = HorizontalAlignment.Right,
                    Margin = new Thickness(16, 8, 16, 12)
                };
                var closeBtn = new Button { Content = "关闭", Width = 80, Height = 30 };
                closeBtn.Click += (_, _) => inviteWindow.Close();
                closePanel.Children.Add(closeBtn);
                Grid.SetRow(closePanel, 1);
                grid.Children.Add(closePanel);

                inviteWindow.Content = grid;
                inviteWindow.ShowDialog();
                await ReloadAsync();
            }
            catch (Exception ex)
            {
                Message.Show($"加载共享邀请失败: {ex.Message}");
            }
        }

        // ── 辅助方法 ─────────────────────────────────────────────────

        private static bool TryGetServerAuth(out string serverUrl, out string token)
        {
            serverUrl = Config.Cfg.ServerUrl?.Trim() ?? string.Empty;
            token = Config.Cfg.UserToken?.Trim() ?? string.Empty;
            return !string.IsNullOrWhiteSpace(serverUrl) && !string.IsNullOrWhiteSpace(token);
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

        private void ShowError(string message)
        {
            pnlLoading.Visibility = Visibility.Collapsed;
            pnlEmpty.Visibility = Visibility.Collapsed;
            pnlError.Visibility = Visibility.Visible;
            txtError.Text = message;
            txtStatus.Text = "连接失败";
        }

        private void ShowSyncDisabled()
        {
            _timer.Stop();
            pnlDevices.Children.Clear();
            pnlLoading.Visibility = Visibility.Collapsed;
            pnlEmpty.Visibility = Visibility.Collapsed;
            pnlError.Visibility = Visibility.Visible;
            txtError.Text = "没有开启同步，请先到设置页启用同步";
            txtStatus.Text = "同步未开启";
            txtServerTime.Text = string.Empty;
            txtCountdown.Text = "-";
            txtRefreshHint.Text = "同步未开启";
        }

        private static string FormatIsoTime(string? iso)
        {
            if (string.IsNullOrWhiteSpace(iso)) return "--";
            try
            {
                var dt = DateTime.Parse(iso).ToLocalTime();
                return dt.ToString("yyyy-MM-dd HH:mm:ss");
            }
            catch { return iso ?? "--"; }
        }

        private static string FormatLastDataTime(string? iso)
        {
            if (string.IsNullOrWhiteSpace(iso)) return "--";
            try
            {
                var dt = DateTime.Parse(iso).ToLocalTime();
                var span = DateTime.Now - dt;
                if (span.TotalSeconds < 60) return $"{(int)span.TotalSeconds}秒前";
                if (span.TotalMinutes < 60) return $"{(int)span.TotalMinutes}分钟前";
                if (span.TotalHours < 24) return $"{(int)span.TotalHours}小时前";
                return dt.ToString("MM-dd HH:mm");
            }
            catch { return "--"; }
        }

        private static string MapSourceType(string? t) => t switch
        {
            "relay" => "中转设备",
            "manual" => "手动创建",
            _ when t?.StartsWith("wpf") == true => "WPF直连",
            _ => t ?? "未知"
        };
    }
}
