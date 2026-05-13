using LTBLL;
using LTBLL.Utils;
using System;
using System.Globalization;
using System.Linq;
using System.Windows.Data;
using System.Windows.Media;

namespace LTControl.Cvrt;

/// <summary>Converts a ShowValueModel ColorBrush string property to a WPF Brush.</summary>
public class Value2Color : IValueConverter
{
    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is ShowValueModel t)
        {
            try
            {
                return new SolidColorBrush((Color)ColorConverter.ConvertFromString(t.ColorBrush ?? "#000000"));
            }
            catch { }
        }
        return new SolidColorBrush(Colors.Black);
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        => throw new NotImplementedException();
}
