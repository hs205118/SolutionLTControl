using System;
using System.Globalization;
using System.Windows.Data;
using System.Windows.Media;

namespace LTControl.Cvrt;

/// <summary>Converts a hex color string like "#FF0000" to a WPF SolidColorBrush.</summary>
public class Str2Color : IValueConverter
{
    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value == null) return new SolidColorBrush(Colors.Black);
        try
        {
            return new SolidColorBrush((Color)ColorConverter.ConvertFromString(value.ToString()!));
        }
        catch
        {
            return new SolidColorBrush(Colors.Black);
        }
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is SolidColorBrush brush)
            return brush.Color.ToString();
        return "#000000";
    }
}
