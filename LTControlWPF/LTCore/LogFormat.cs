using System.Text;

namespace LTCore;

/// <summary>
/// Builds localization keys with arguments for UI-layer translation.
/// </summary>
public static class LogFormat
{
    public const char ArgSeparator = '\u001E';

    public static string Of(string key) => key;

    public static string Of(string key, params object?[] args)
    {
        if (args == null || args.Length == 0)
            return key;

        var sb = new StringBuilder(key);
        foreach (var arg in args)
        {
            sb.Append(ArgSeparator);
            sb.Append(arg);
        }

        return sb.ToString();
    }
}
