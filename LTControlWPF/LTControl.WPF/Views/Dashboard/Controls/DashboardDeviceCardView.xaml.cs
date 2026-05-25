using LTBLL.Dashboard;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace LTControl.Views.Dashboard.Controls;

public partial class DashboardDeviceCardView : UserControl
{
    public DashboardDeviceCardView()
    {
        InitializeComponent();
    }

    private LocalDirectDeviceItemModel? Device => DataContext as LocalDirectDeviceItemModel;

    private DashboardLocalPage? HostPage =>
        DashboardVisualTreeHelper.FindParent<DashboardLocalPage>(this);

    private void Card_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (Device != null)
        {
            HostPage?.SelectDevice(Device);
            e.Handled = true;
        }
    }

    private void ToggleBind_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device == null)
        {
            return;
        }

        if (Device.IsBound || Device.CanCancelConnect)
        {
            HostPage?.UnbindDevice(Device);
        }
        else
        {
            HostPage?.BindDevice(Device);
        }
    }

    private void ToggleRecord_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device == null)
        {
            return;
        }

        if (Device.IsRecording)
        {
            HostPage?.StopRecording(Device);
        }
        else
        {
            HostPage?.StartRecording(Device);
        }
    }

    private void Expand_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device != null)
        {
            HostPage?.ExpandDevice(Device);
        }
    }

    private void Remove_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device == null)
        {
            return;
        }

        HostPage?.RemoveDevice(Device);
    }

    private void Sync_Changed(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device != null && sender is CheckBox cb)
        {
            HostPage?.SaveSync(Device, cb.IsChecked == true);
        }
    }
}
