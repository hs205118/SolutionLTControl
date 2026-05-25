using System;
using System.Globalization;
using System.Windows.Data;
using System.Windows.Media;

namespace LTControl.Cvrt;

/// <summary>Converts hex byte value to "0xXX" display string and back.</summary>
public class DemHexCvrt : IValueConverter
{
    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        int result = 0;
        if (value != null)
            int.TryParse(value.ToString(), out result);
        return "0x" + result.ToString("X2");
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        var val = value as string;
        if (val != null)
        {
            try { return System.Convert.ToInt32(val, 16); }
            catch { }
        }
        return -1;
    }
}
