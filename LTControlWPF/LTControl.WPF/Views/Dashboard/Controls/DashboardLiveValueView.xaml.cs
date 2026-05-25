using System.Windows;
using System.Windows.Controls;
using LTBLL.Dashboard;

namespace LTControl.Views.Dashboard.Controls;

public partial class DashboardLiveValueView : UserControl
{
    public static readonly DependencyProperty LiveChannelProperty =
        DependencyProperty.Register(nameof(LiveChannel), typeof(LocalDirectChannelModel), typeof(DashboardLiveValueView));

    public static readonly DependencyProperty ValueFontSizeProperty =
        DependencyProperty.Register(nameof(ValueFontSize), typeof(double), typeof(DashboardLiveValueView), new PropertyMetadata(42.0));

    public static readonly DependencyProperty FontSizeProperty =
        DependencyProperty.Register(nameof(FontSize), typeof(double), typeof(DashboardLiveValueView), new PropertyMetadata(12.0));

    public LocalDirectChannelModel? LiveChannel
    {
        get => (LocalDirectChannelModel?)GetValue(LiveChannelProperty);
        set => SetValue(LiveChannelProperty, value);
    }

    public double ValueFontSize
    {
        get => (double)GetValue(ValueFontSizeProperty);
        set => SetValue(ValueFontSizeProperty, value);
    }

    public new double FontSize
    {
        get => (double)GetValue(FontSizeProperty);
        set => SetValue(FontSizeProperty, value);
    }

    public DashboardLiveValueView()
    {
        InitializeComponent();
    }
}
