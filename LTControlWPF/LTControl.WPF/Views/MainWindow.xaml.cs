using LTBLL;
using LTBLL.Utils;
using LTControl.ViewModels;
using LTCore;
using System;
using System.Collections.ObjectModel;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace LTControl.Views;

public partial class MainWindow : Window
{
    public static MainWindow? Instance { get; private set; }

    public MainWindow()
    {
        InitializeComponent();
        Instance = this;

        try
        {
            var vDataModel = new MainModel((LanguageItem curLanguageItem) =>
            {
                LangButton.Content = curLanguageItem.DisplayName;
                Config.Cfg.CurrLanguage = curLanguageItem;
                Config.ConfigAll();
                App.ApplyLanguageToOpenWindows();
            });
            vDataModel.LanguageItems = new ObservableCollection<LanguageItem>();
            LocalizationManager.Instance.LoadLanguageList(vDataModel.LanguageItems);
            EnsureCurrentLanguage(vDataModel.LanguageItems);
            DataContext = vDataModel;

            // Load default language
            LocalizationManager.Instance.LoadLanguageAsync(Config.Cfg.CurrLanguage);
            LangButton.Content = Config.Cfg.CurrLanguage.DisplayName;
        }
        catch (Exception ex)
        {
            Message.Show(ex.Message);
            return;
        }

        SetBackGround();
    }

    private static void EnsureCurrentLanguage(ObservableCollection<LanguageItem> languageItems)
    {
        if (languageItems.Count == 0)
            return;

        if (string.IsNullOrWhiteSpace(Config.Cfg.CurrLanguage.Code))
        {
            Config.Cfg.CurrLanguage = languageItems.FirstOrDefault(s => s.Code == "en")
                                      ?? languageItems.First();
            Config.ConfigAll();
            return;
        }

        var matched = languageItems.FirstOrDefault(s => s.Code == Config.Cfg.CurrLanguage.Code);
        if (matched != null && string.IsNullOrWhiteSpace(Config.Cfg.CurrLanguage.DisplayName))
        {
            Config.Cfg.CurrLanguage.DisplayName = matched.DisplayName;
            Config.ConfigAll();
        }
    }

    private void LangButton_Click(object sender, RoutedEventArgs e)
    {
        var vm = DataContext as MainModel;
        if (vm == null) return;

        var menu = new ContextMenu();
        var culture = CultureInfo.InstalledUICulture;
        foreach (var item in vm.LanguageItems)
        {
            if ("zh" != culture.TwoLetterISOLanguageName && item.Code == "zh")
                continue;
            var menuItem = new MenuItem
            {
                Header = item.DisplayName,
                Command = vm.SelectLanguageCommand,
                CommandParameter = item
            };
            menu.Items.Add(menuItem);
        }
        menu.PlacementTarget = LangButton;
        menu.IsOpen = true;
    }

    private void Window_Closing(object sender, System.ComponentModel.CancelEventArgs e)
    {
        mainView?.mainPanel?.Data.StopMonitoring();
        LogWriter.StopRecoder();
        Config.ConfigAll();
    }

    private void Window_Loaded(object sender, RoutedEventArgs e) { }

    public void SetBackGround()
    {
        if (!string.IsNullOrEmpty(Config.BackImage) && File.Exists(Config.BackImage))
        {
            SetBackGround(Config.BackImage);
        }
        else
        {
            Background = new SolidColorBrush(Color.FromRgb(0xFF, 0xFF, 0xFF));
            panelBack.Background = new SolidColorBrush(Color.FromArgb(Config.Cfg.Op, 0xFF, 0xFF, 0xFF));
        }
    }

    public void SetBackGround(string path)
    {
        var bitmap = new BitmapImage(new Uri(path, UriKind.Absolute));
        var imageBrush = new ImageBrush(bitmap) { Stretch = Stretch.Fill };
        Background = imageBrush;
        panelBack.Background = new SolidColorBrush(Color.FromArgb(Config.Cfg.Op, 0xFF, 0xFF, 0xFF));
    }

    private void btnHelp_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            if (File.Exists(Config.HelpPdfFile))
            {
                var info = new System.Diagnostics.ProcessStartInfo(Config.HelpPdfFile)
                    { UseShellExecute = true };
                System.Diagnostics.Process.Start(info);
            }
            else
            {
                Message.Show(Config.HelpPdfFile + " no file found");
            }
        }
        catch (Exception ex)
        {
            Message.Show(ex.ToString());
        }
    }

    private void Panel_MouseDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ChangedButton != MouseButton.Left || e.ButtonState != MouseButtonState.Pressed)
            return;

        if (e.GetPosition(this).Y > 30 || HasInteractiveAncestor(e.OriginalSource as DependencyObject))
            return;

        DragMove();
    }

    private static bool HasInteractiveAncestor(DependencyObject? source)
    {
        while (source != null)
        {
            if (source is ButtonBase || source is MenuItem || source is TextBoxBase || source is Selector)
                return true;

            source = VisualTreeHelper.GetParent(source);
        }

        return false;
    }

    private void btnMinimize_Click(object sender, RoutedEventArgs e)
        => WindowState = WindowState.Minimized;

    private void btnMaximize_Click(object sender, RoutedEventArgs e)
    {
        if (WindowState == WindowState.Maximized)
        {
            WindowState = WindowState.Normal;
        }
        else
        {
            // Constrain to work area so the window doesn't cover the taskbar.
            // This is required for WindowStyle=None + AllowsTransparency=True windows.
            var workArea = SystemParameters.WorkArea;
            MaxWidth = workArea.Width;
            MaxHeight = workArea.Height;
            WindowState = WindowState.Maximized;
        }
    }

    private void Window_StateChanged(object sender, EventArgs e)
    {
        // Remove MaxWidth/MaxHeight constraints whenever we leave Maximized state
        // so the user can freely resize the window afterwards.
        if (WindowState != WindowState.Maximized)
        {
            MaxWidth = double.PositiveInfinity;
            MaxHeight = double.PositiveInfinity;
        }

        // Keep the maximize button icon in sync
        if (btnMaximize != null)
            btnMaximize.Content = WindowState == WindowState.Maximized ? "❐" : "□";
    }

    private void btnClose_Click(object sender, RoutedEventArgs e)
        => Close();
}
