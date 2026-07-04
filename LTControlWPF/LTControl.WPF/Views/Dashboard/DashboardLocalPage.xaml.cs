using LTBLL.Dashboard;
using LTBLL.Services;
using LTBLL.Utils;
using LTControl.Views;
using System.Linq;
using System.Collections.Specialized;
using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;

namespace LTControl.Views.Dashboard;

public partial class DashboardLocalPage : UserControl
{
    private DashboardPanelModel? _model;

    public DashboardLocalPage()
    {
        InitializeComponent();
        Loaded += (_, _) => UpdateDeviceListScroll();
        SizeChanged += (_, _) => UpdateDeviceListScroll();
    }

    public void AttachModel(DashboardPanelModel model)
    {
        if (_model != null)
        {
            _model.PropertyChanged -= Model_PropertyChanged;
            _model.Devices.CollectionChanged -= Devices_CollectionChanged;
        }

        _model = model;
        DataContext = model;
        _model.PropertyChanged += Model_PropertyChanged;
        _model.Devices.CollectionChanged += Devices_CollectionChanged;
        ApplyPaneLayout();
        UpdateDeviceListScroll();
    }

    private void Devices_CollectionChanged(object? sender, NotifyCollectionChangedEventArgs e)
    {
        Dispatcher.BeginInvoke(UpdateDeviceListScroll);
    }

    private void Model_PropertyChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName is nameof(DashboardPanelModel.IsLeftPaneMaximized)
            or nameof(DashboardPanelModel.IsRightPaneMaximized))
        {
            ApplyPaneLayout();
        }
    }

    private void UpdateDeviceListScroll()
    {
        if (deviceScroll == null)
        {
            return;
        }

        deviceScroll.UpdateLayout();
        var needsScroll = deviceScroll.ExtentHeight > deviceScroll.ViewportHeight + 1;
        deviceScroll.VerticalScrollBarVisibility = needsScroll
            ? ScrollBarVisibility.Auto
            : ScrollBarVisibility.Hidden;
    }

    private void ApplyPaneLayout()
    {
        if (_model == null)
        {
            return;
        }

        if (_model.IsRightPaneMaximized)
        {
            colLeft.Width = new GridLength(0);
            colSplitter.Width = new GridLength(0);
            colRight.Width = new GridLength(1, GridUnitType.Star);
            leftPane.Visibility = Visibility.Collapsed;
            paneSplitter.Visibility = Visibility.Collapsed;
            rightPane.Visibility = Visibility.Visible;
            Grid.SetColumn(rightPane, 0);
            Grid.SetColumnSpan(rightPane, 3);
            return;
        }

        if (_model.IsLeftPaneMaximized)
        {
            colLeft.Width = new GridLength(1, GridUnitType.Star);
            colSplitter.Width = new GridLength(0);
            colRight.Width = new GridLength(0);
            leftPane.Visibility = Visibility.Visible;
            paneSplitter.Visibility = Visibility.Collapsed;
            rightPane.Visibility = Visibility.Collapsed;
            Grid.SetColumn(leftPane, 0);
            Grid.SetColumnSpan(leftPane, 3);
            return;
        }

        colLeft.Width = new GridLength(1, GridUnitType.Star);
        colSplitter.Width = new GridLength(8);
        colRight.Width = new GridLength(1, GridUnitType.Star);
        leftPane.Visibility = Visibility.Visible;
        rightPane.Visibility = Visibility.Visible;
        paneSplitter.Visibility = Visibility.Visible;
        Grid.SetColumn(leftPane, 0);
        Grid.SetColumnSpan(leftPane, 1);
        Grid.SetColumn(rightPane, 2);
        Grid.SetColumnSpan(rightPane, 1);
        UpdateDeviceListScroll();
    }

    public void SelectDevice(LocalDirectDeviceItemModel device)
    {
        if (_model != null)
        {
            _model.SelectedDevice = device;
        }
    }

    public void BindDevice(LocalDirectDeviceItemModel device)
    {
        if (_model == null)
        {
            return;
        }

        _model.SelectedDevice = device;
        if (!LocalDirectConnectDialog.TryShow(
                Window.GetWindow(this)!,
                device.DisplayName,
                string.IsNullOrWhiteSpace(device.Config.PortName) ? "COM2" : device.Config.PortName,
                device.Config.BaudRate,
                out var port,
                out var baud))
        {
            return;
        }

        var err = _model.PrepareBindDevice(device.Id, port, baud);
        if (!string.IsNullOrEmpty(err))
        {
            Message.Show(err);
            return;
        }

        var canceled = false;
        _model.ConnectBoundDevice(device.Id, () => canceled, (success, message) =>
        {
            if (!success && !string.IsNullOrEmpty(message))
            {
                Message.Show(message);
            }
            Dispatcher.BeginInvoke(UpdateDeviceListScroll);
        });
    }

    public void UnbindDevice(LocalDirectDeviceItemModel device)
    {
        _model?.UnbindDevice(device.Id);
        Dispatcher.BeginInvoke(UpdateDeviceListScroll);
    }

    public void RemoveDevice(LocalDirectDeviceItemModel device)
    {
        if (_model == null)
        {
            return;
        }

        var result = MessageBox.Show(
            Window.GetWindow(this)!,
            $"确定要移除采集配置「{device.DisplayName}」吗？\n移除后该配置与采集记录将一并删除。",
            "确认移除",
            MessageBoxButton.YesNo,
            MessageBoxImage.Question);
        if (result != MessageBoxResult.Yes)
        {
            return;
        }

        _model.RemoveDevice(device.Id);
        Dispatcher.BeginInvoke(UpdateDeviceListScroll);
    }

    public void MoveDeviceUp(LocalDirectDeviceItemModel device)
    {
        _model?.MoveDeviceUp(device.Id);
        Dispatcher.BeginInvoke(UpdateDeviceListScroll);
    }

    public void MoveDeviceDown(LocalDirectDeviceItemModel device)
    {
        _model?.MoveDeviceDown(device.Id);
        Dispatcher.BeginInvoke(UpdateDeviceListScroll);
    }

    public void StartRecording(LocalDirectDeviceItemModel device)
    {
        _ = StartRecordingAsync(device);
    }

    private async System.Threading.Tasks.Task StartRecordingAsync(LocalDirectDeviceItemModel device)
    {
        if (device.IsRecordChanging)
        {
            return;
        }

        device.IsRecordChanging = true;
        try
        {
            await Dispatcher.InvokeAsync(() => { }, System.Windows.Threading.DispatcherPriority.Background);
            var err = _model?.StartRecording(device.Id);
            if (!string.IsNullOrEmpty(err))
            {
                Message.Show(err!);
            }
        }
        finally
        {
            device.IsRecordChanging = false;
        }
    }

    public void StopRecording(LocalDirectDeviceItemModel device)
    {
        _ = StopRecordingAsync(device);
    }

    private async System.Threading.Tasks.Task StopRecordingAsync(LocalDirectDeviceItemModel device)
    {
        if (device.IsRecordChanging)
        {
            return;
        }

        device.IsRecordChanging = true;
        try
        {
            await Dispatcher.InvokeAsync(() => { }, System.Windows.Threading.DispatcherPriority.Background);
            _model?.StopRecording(device.Id);
        }
        finally
        {
            device.IsRecordChanging = false;
        }
    }

    public void ExpandDevice(LocalDirectDeviceItemModel device)
    {
        _model?.ExpandDevice(device.Id);
    }

    public void ShowMeasurementReports(LocalDirectDeviceItemModel device)
    {
        _ = ShowMeasurementReportsAsync(device);
    }

    private async System.Threading.Tasks.Task ShowMeasurementReportsAsync(LocalDirectDeviceItemModel device)
    {
        if (string.IsNullOrWhiteSpace(device.Config.ServerDeviceId))
        {
            Message.Show("该本地采集配置尚未同步到服务器，暂无采集报告");
            return;
        }

        var serverUrl = Config.Cfg.ServerUrl?.Trim();
        var token = Config.Cfg.UserToken?.Trim();
        if (string.IsNullOrWhiteSpace(serverUrl) || string.IsNullOrWhiteSpace(token))
        {
            Message.Show("请先登录");
            return;
        }

        try
        {
            var api = new MonitorBoardApiService();
            var snapshot = await api.SnapshotAsync(serverUrl, token);
            var serverDevice = snapshot?.Devices.FirstOrDefault(d =>
                string.Equals(d.BusinessDeviceId, device.Config.ServerDeviceId, System.StringComparison.OrdinalIgnoreCase));
            if (serverDevice == null)
            {
                Message.Show("未找到该本地采集配置对应的服务端设备");
                return;
            }

            var reports = await api.ReportsAsync(serverUrl, token, serverDevice.DeviceId);
            var window = new Window
            {
                Title = $"采集报告 - {device.DisplayName}",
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
            grid.Columns.Add(new DataGridTextColumn { Header = "记录数", Binding = new System.Windows.Data.Binding("PacketCount"), Width = new DataGridLength(80) });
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
                        api,
                        serverUrl,
                        token,
                        serverDevice.DeviceId,
                        report.SessionId,
                        report.ReportName ?? device.DisplayName);
                }
                catch (System.Exception ex)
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
        catch (System.Exception ex)
        {
            Message.Show($"加载采集报告失败: {ex.Message}");
        }
    }

    private void AddDevice_Click(object sender, RoutedEventArgs e)
    {
        if (_model == null)
        {
            return;
        }

        if (!LocalDirectDeviceDialog.TryShow(Window.GetWindow(this), null, out var name))
        {
            return;
        }

        var err = _model.AddDevice(name);
        if (!string.IsNullOrEmpty(err))
        {
            Message.Show(err);
        }
        else
        {
            UpdateDeviceListScroll();
        }
    }

    private void MaxLeft_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        _model?.ToggleLeftPaneMaximize();
    }

    private void MaxRight_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        _model?.ToggleRightPaneMaximize();
    }

}
