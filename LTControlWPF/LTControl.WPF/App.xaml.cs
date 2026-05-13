using LTBLL.Utils;
using LTControl.Views;
using LiveChartsCore;
using LiveChartsCore.SkiaSharpView;
using SkiaSharp;
using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;

namespace LTControl;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        LogWriter.StartRecoder();

        // UI thread exceptions
        DispatcherUnhandledException += (sender, ex) =>
        {
            LogWriter.W("UI线程异常：" + ex.Exception.ToString());
            MessageBox.Show("UI线程异常：" + ex.Exception.Message, "错误", MessageBoxButton.OK, MessageBoxImage.Error);
            ex.Handled = true;
        };

        // Task exceptions
        TaskScheduler.UnobservedTaskException += (sender, ex) =>
        {
            LogWriter.W("Task异常：" + ex.Exception.ToString());
            ex.SetObserved();
        };

        AppDomain.CurrentDomain.UnhandledException += (sender, ex) =>
        {
            LogWriter.W("非UI线程异常：" + ex.ExceptionObject.ToString());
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
}
