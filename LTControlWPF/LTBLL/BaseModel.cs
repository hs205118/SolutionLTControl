using Prism.Mvvm;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{
    public class BaseModel:BindableBase
    {
        public LocalizationManager Loc => LocalizationManager.Instance;

        public BaseModel()
        {
            LocalizationManager.Instance.PropertyChanged += (_, _) =>
                RaisePropertyChanged(nameof(Loc));
        }

        // NOTE: BaseModel must NOT shadow BindableBase.PropertyChanged.
        // All notifications must go through RaisePropertyChanged so that
        // WPF bindings (subscribed via INotifyPropertyChanged interface →
        // BindableBase.PropertyChanged) and code subscribers both receive them.
        protected void OnPropertyChanged(string? name)
        {
            RaisePropertyChanged(name);
        }
    }
}
