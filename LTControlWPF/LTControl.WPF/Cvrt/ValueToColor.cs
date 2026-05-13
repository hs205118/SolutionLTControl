using LTBLL;
using LTBLL.Utils;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows.Data;
using System.Windows.Media;

namespace LTControl.Cvrt;

/// <summary>Multi-binding converter: (ShowValueModel, CurrValue) -> SolidColorBrush</summary>
public class ValueToColor : IMultiValueConverter
{
    public object Convert(object[] values, Type targetType, object parameter, CultureInfo culture)
    {
        var t = values.Length > 0 ? values[0] as ShowValueModel : null;
        if (t == null) return new SolidColorBrush(Colors.Black);

        try
        {
            return new SolidColorBrush((Color)ColorConverter.ConvertFromString(t.ColorBrush ?? "#000000"));
        }
        catch
        {
            return new SolidColorBrush(Colors.Black);
        }
    }

    public object[] ConvertBack(object value, Type[] targetTypes, object parameter, CultureInfo culture)
        => throw new NotImplementedException();
}
