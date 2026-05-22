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
            var colorText = string.IsNullOrWhiteSpace(t.ColorBrush)
                ? GetAlarmColor(t)
                : t.ColorBrush;
            if (TryCreateBrush(colorText, out var brush))
                return brush;

            colorText = GetAlarmColor(t);
            if (TryCreateBrush(colorText, out brush))
                return brush;
        }
        return new SolidColorBrush(Colors.Black);
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        => throw new NotImplementedException();

    private static bool TryCreateBrush(string? colorText, out SolidColorBrush brush)
    {
        try
        {
            brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString(colorText ?? "#000000"));
            return true;
        }
        catch
        {
            brush = new SolidColorBrush(Colors.Black);
            return false;
        }
    }

    private static string GetAlarmColor(ShowValueModel model)
    {
        var dev = Config.DevList.FirstOrDefault(s => s.Code == model.DevCode);
        if (dev == null || !double.TryParse(model.CurrValue, out var value))
            return "#000000";

        if (dev.EnableMaxAlarm && dev.MaxValue <= value)
            return dev.MaxAlarmColor;

        if (dev.EnableMinAlarm && dev.MinValue >= value)
            return dev.MinAlarmColor;

        return "#000000";
    }
}
