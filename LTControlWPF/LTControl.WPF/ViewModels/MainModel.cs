using CommunityToolkit.Mvvm.Input;
using LTBLL;
using LTBLL.Utils;
using System;
using System.Collections.ObjectModel;
using System.Windows.Input;

namespace LTControl.ViewModels;

public class MainModel : BaseModel
{
    public ObservableCollection<LanguageItem> LanguageItems { get; set; } = new();

    public ICommand SelectLanguageCommand { get; }

    protected Action<LanguageItem> _ActionChangeLanguage { get; set; }

    public MainModel(Action<LanguageItem> actionChangeLanguage)
    {
        _ActionChangeLanguage = actionChangeLanguage;

        SelectLanguageCommand = new RelayCommand<LanguageItem>(item =>
        {
            if (item == null) return;
            LocalizationManager.Instance.LoadLanguageAsync(item);
            _ActionChangeLanguage(item);
        });
    }
}
