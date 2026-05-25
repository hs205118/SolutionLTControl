using System.Windows;
using System.Windows.Media;

namespace LTControl.Views.Dashboard;

internal static class DashboardVisualTreeHelper
{
    public static T? FindParent<T>(DependencyObject? child) where T : DependencyObject
    {
        while (child != null)
        {
            if (child is T match)
            {
                return match;
            }

            child = VisualTreeHelper.GetParent(child);
        }

        return null;
    }
}
