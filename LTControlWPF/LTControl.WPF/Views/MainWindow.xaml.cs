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

    private bool _syncingLanguage;

    public MainWindow()
    {
        InitializeComponent();
        Instance = this;

        try
        {
            var vDataModel = new MainModel((LanguageItem curLanguageItem) =>
            {
                Config.Cfg.CurrLanguage = curLanguageItem;
                Config.ConfigAll();
                App.ApplyLanguageToOpenWindows();
                SyncLanguageComboSelection();
            });
            vDataModel.LanguageItems = new ObservableCollection<LanguageItem>();
            LocalizationManager.Instance.LoadLanguageList(vDataModel.LanguageItems);
            EnsureCurrentLanguage(vDataModel.LanguageItems);
            DataContext = vDataModel;

            LocalizationManager.Instance.LoadLanguageAsync(Config.Cfg.CurrLanguage);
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

    private void Window_Loaded(object sender, RoutedEventArgs e)
    {
        if (DataContext is not MainModel vm)
            return;

        var culture = CultureInfo.InstalledUICulture;
        LangCombo.ItemsSource = vm.LanguageItems
            .Where(item => culture.TwoLetterISOLanguageName == "zh" || item.Code != "zh")
            .ToList();
        SyncLanguageComboSelection();
    }

    private void SyncLanguageComboSelection()
    {
        if (LangCombo.ItemsSource == null)
            return;

        _syncingLanguage = true;
        var items = LangCombo.ItemsSource.Cast<LanguageItem>();
        var selected = items.FirstOrDefault(s => s.Code == Config.Cfg.CurrLanguage.Code)
                       ?? items.FirstOrDefault();
        LangCombo.SelectedItem = selected;
        _syncingLanguage = false;
    }

    private void LangCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_syncingLanguage || LangCombo.SelectedItem is not LanguageItem item)
            return;

        if (DataContext is not MainModel vm)
            return;

        if (Config.Cfg.CurrLanguage.Code == item.Code)
            return;

        vm.SelectLanguageCommand.Execute(item);
    }

    private void Window_Closing(object sender, System.ComponentModel.CancelEventArgs e)
    {
        mainView?.mainPanel?.Data.StopMonitoring();
        LogWriter.StopRecoder();
        Config.ConfigAll();
    }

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
                Message.Show(
                    LocalizationManager.Instance.Translate("帮助文件不存在") + ": " + Config.HelpPdfFile);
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
            var workArea = SystemParameters.WorkArea;
            MaxWidth = workArea.Width;
            MaxHeight = workArea.Height;
            WindowState = WindowState.Maximized;
        }
    }

    private void Window_StateChanged(object sender, EventArgs e)
    {
        if (WindowState != WindowState.Maximized)
        {
            MaxWidth = double.PositiveInfinity;
            MaxHeight = double.PositiveInfinity;
        }

        if (btnMaximize != null)
            btnMaximize.Content = WindowState == WindowState.Maximized ? "❐" : "□";
    }

    private void btnClose_Click(object sender, RoutedEventArgs e)
        => Close();
}
