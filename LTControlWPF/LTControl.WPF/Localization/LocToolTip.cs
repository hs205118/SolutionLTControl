using LTBLL;
using System.ComponentModel;
using System.Windows;

namespace LTControl.Localization;

/// <summary>
/// Sets a localized ToolTip from a language JSON key; refreshes when the active language changes.
/// </summary>
public static class LocToolTip
{
    public static readonly DependencyProperty KeyProperty = DependencyProperty.RegisterAttached(
        "Key",
        typeof(string),
        typeof(LocToolTip),
        new PropertyMetadata(null, OnKeyChanged));

    private static readonly DependencyProperty HandlerProperty = DependencyProperty.RegisterAttached(
        "Handler",
        typeof(PropertyChangedEventHandler),
        typeof(LocToolTip));

    public static void SetKey(DependencyObject element, string? value)
        => element.SetValue(KeyProperty, value);

    public static string? GetKey(DependencyObject element)
        => (string?)element.GetValue(KeyProperty);

    private static void OnKeyChanged(DependencyObject d, DependencyPropertyChangedEventArgs e)
    {
        if (d is not FrameworkElement element)
            return;

        Detach(element);
        var key = e.NewValue as string;
        if (string.IsNullOrWhiteSpace(key))
        {
            element.ToolTip = null;
            return;
        }

        void Update() => element.ToolTip = LocalizationManager.Instance.Translate(key);
        PropertyChangedEventHandler handler = (_, _) => Update();

        SetHandler(element, handler);
        LocalizationManager.Instance.PropertyChanged += handler;
        element.Unloaded += Element_Unloaded;
        Update();
    }

    private static void Element_Unloaded(object sender, RoutedEventArgs e)
    {
        if (sender is FrameworkElement element)
            Detach(element);
    }

    private static void Detach(FrameworkElement element)
    {
        element.Unloaded -= Element_Unloaded;
        var handler = GetHandler(element);
        if (handler != null)
            LocalizationManager.Instance.PropertyChanged -= handler;
        SetHandler(element, null);
    }

    private static PropertyChangedEventHandler? GetHandler(FrameworkElement element)
        => (PropertyChangedEventHandler?)element.GetValue(HandlerProperty);

    private static void SetHandler(FrameworkElement element, PropertyChangedEventHandler? handler)
        => element.SetValue(HandlerProperty, handler);
}
