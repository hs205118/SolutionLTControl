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
                OnPropertyChanged(nameof(Loc));
        }

        public event PropertyChangedEventHandler? PropertyChanged;

        protected void OnPropertyChanged(string? name)
        {
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
        }
    }
}
