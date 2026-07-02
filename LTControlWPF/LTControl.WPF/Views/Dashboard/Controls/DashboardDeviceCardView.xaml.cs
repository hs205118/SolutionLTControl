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

    private void MoveUp_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device != null)
        {
            HostPage?.MoveDeviceUp(Device);
        }
    }

    private void MoveDown_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device != null)
        {
            HostPage?.MoveDeviceDown(Device);
        }
    }

    private void ToggleCollapse_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device != null)
        {
            Device.IsCollapsed = !Device.IsCollapsed;
        }
    }

    private void More_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if (Device == null || sender is not Button btn)
        {
            return;
        }

        var menu = new ContextMenu();
        var reportItem = new MenuItem { Header = "采集报告" };
        reportItem.Click += (_, _) => HostPage?.ShowMeasurementReports(Device);
        menu.Items.Add(reportItem);
        btn.ContextMenu = menu;
        menu.PlacementTarget = btn;
        menu.IsOpen = true;
    }

}
