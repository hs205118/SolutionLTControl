using LTBLL.Utils;
using System.IO;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace LTControl.ViewModels;

public partial class MainViewModel : ViewModelBase
{
    public static MainViewModel Instance { get; private set; } = null!;

    public MainViewModel()
    {
        Instance = this;

        if (!string.IsNullOrEmpty(Config.IconImage) && File.Exists(Config.IconImage))
        {
            SetIcon(Config.IconImage);
        }
    }

    private BitmapImage? _icon;
    public BitmapImage? Icon
    {
        get => _icon;
        set => RaiseAndSetIfChanged(ref _icon, value);
    }

    public void SetIcon(string path)
    {
        try
        {
            var bmp = new BitmapImage();
            bmp.BeginInit();
            bmp.UriSource = new System.Uri(path);
            bmp.CacheOption = BitmapCacheOption.OnLoad;
            bmp.EndInit();
            Icon = bmp;
        }
        catch { }
    }

    /// <summary>
    /// 饼图内径，保留与 Avalonia 版本一致的全局配置点。
    /// </summary>
    public static int PieInnerRadius = 35;
}
