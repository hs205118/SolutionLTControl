using System.Windows;
using System.Windows.Controls;

namespace LTControl.Views.Dashboard.Controls;

public partial class DashboardPaneToolButton : UserControl
{
    public static readonly DependencyProperty ToolTipTextProperty =
        DependencyProperty.Register(nameof(ToolTipText), typeof(string), typeof(DashboardPaneToolButton));

    public event RoutedEventHandler? Click;

    public string ToolTipText
    {
        get => (string)GetValue(ToolTipTextProperty);
        set => SetValue(ToolTipTextProperty, value);
    }

    public DashboardPaneToolButton()
    {
        InitializeComponent();
    }

    private void Button_Click(object sender, RoutedEventArgs e)
    {
        Click?.Invoke(this, e);
    }
}
