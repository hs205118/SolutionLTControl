using LTBLL;
using LTBLL.Utils;
using LTControl.Views;
using LiveChartsCore;
using LiveChartsCore.SkiaSharpView;
using SkiaSharp;
using System;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Threading;

namespace LTControl;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        LogWriter.StartRecoder();
        EnsureDefaultLanguage();

        // UI thread exceptions
        DispatcherUnhandledException += (sender, ex) =>
        {
            LogWriter.W("UI线程异常：" + ex.Exception);
            ShowError("UI线程异常：" + ex.Exception.Message);
            ex.Handled = true;
        };

        // Task exceptions
        TaskScheduler.UnobservedTaskException += (sender, ex) =>
        {
            LogWriter.W("Task异常：" + ex.Exception);
            ShowError("任务异常：" + ex.Exception.Message);
            ex.SetObserved();
        };

        AppDomain.CurrentDomain.UnhandledException += (sender, ex) =>
        {
            LogWriter.W("非UI线程异常：" + ex.ExceptionObject);
            ShowError("非UI线程异常：" + ex.ExceptionObject);
        };

        AppDomain.CurrentDomain.ProcessExit += (s, ev) =>
        {
            LogWriter.StopRecoder();
            Config.ConfigAll();
        };

        LiveCharts.Configure(config =>
        {
            var typeface = SKTypeface.FromFamilyName("Microsoft YaHei");
            config.HasGlobalSKTypeface(typeface);
        });

        base.OnStartup(e);
    }

    private static void EnsureDefaultLanguage()
    {
        try
        {
            var defaultLang = Config.Cfg.CurrLanguage;
            if (string.IsNullOrWhiteSpace(defaultLang.Code))
            {
                defaultLang.Code = "en";
                defaultLang.DisplayName = "English";
                Config.ConfigAll();
            }

            LocalizationManager.Instance.LoadLanguageAsync(defaultLang);
        }
        catch (Exception ex)
        {
            LogWriter.W("加载默认语言失败：" + ex);
        }
    }

    public static void ShowError(string message)
    {
        void Show()
        {
            try
            {
                Message.Show(message, LocalizationManager.Instance.Translate("错误"), Current?.MainWindow);
            }
            catch
            {
                MessageBox.Show(message, LocalizationManager.Instance.Translate("错误"), MessageBoxButton.OK, MessageBoxImage.Error);
            }
        }

        var dispatcher = Current?.Dispatcher;
        if (dispatcher == null || dispatcher.CheckAccess())
            Show();
        else
            dispatcher.BeginInvoke(Show);
    }

    public static void ApplyLanguageToOpenWindows()
    {
        try
        {
            var culture = System.Globalization.CultureInfo.CurrentUICulture;
            var language = XmlLanguage.GetLanguage(culture.IetfLanguageTag);
            foreach (Window window in Current.Windows)
            {
                ApplyLanguage(window, language);
            }
        }
        catch (Exception ex)
        {
            LogWriter.W("刷新界面语言失败：" + ex);
        }
    }

    private static void ApplyLanguage(DependencyObject element, XmlLanguage language)
    {
        if (element is FrameworkElement frameworkElement)
            frameworkElement.Language = language;

        if (element is FrameworkContentElement contentElement)
            contentElement.Language = language;

        var count = VisualTreeHelper.GetChildrenCount(element);
        for (var i = 0; i < count; i++)
        {
            ApplyLanguage(VisualTreeHelper.GetChild(element, i), language);
        }
    }
}
