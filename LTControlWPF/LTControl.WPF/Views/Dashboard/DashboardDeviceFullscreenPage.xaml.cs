using LTBLL.Dashboard;
using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;

namespace LTControl.Views.Dashboard;

public partial class DashboardDeviceFullscreenPage : UserControl
{
    private DashboardPanelModel? _shellModel;
    private LocalDirectDeviceItemModel? _expandedDevice;

    public DashboardDeviceFullscreenPage()
    {
        InitializeComponent();
    }

    public void AttachShell(DashboardPanelModel shellModel)
    {
        if (_shellModel != null)
        {
            _shellModel.PropertyChanged -= ShellModel_PropertyChanged;
        }

        _shellModel = shellModel;
        _shellModel.PropertyChanged += ShellModel_PropertyChanged;
        UpdateDeviceContext();
    }

    private void ShellModel_PropertyChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName == nameof(DashboardPanelModel.ExpandedDevice))
        {
            UpdateDeviceContext();
        }
    }

    private void UpdateDeviceContext()
    {
        if (_expandedDevice != null)
        {
            _expandedDevice.PropertyChanged -= Device_PropertyChanged;
        }

        _expandedDevice = _shellModel?.ExpandedDevice;
        if (_expandedDevice != null)
        {
            _expandedDevice.PropertyChanged += Device_PropertyChanged;
        }

        DataContext = _expandedDevice;
    }

    private void Device_PropertyChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName is nameof(LocalDirectDeviceItemModel.LiveChannel)
            or nameof(LocalDirectDeviceItemModel.RecentLiveItems)
            or nameof(LocalDirectDeviceItemModel.StatusText)
            or nameof(LocalDirectDeviceItemModel.HasLiveData))
        {
            DataContext = null;
            DataContext = _expandedDevice;
        }
    }

    private void Collapse_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        _shellModel?.CollapseExpanded();
    }
}
