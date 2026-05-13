using LTBLL;
using LTBLL.Utils;
using System.Collections.ObjectModel;
using System.Windows;

namespace LTControl;

public partial class WinDevConfig : Window
{
    public WinDevConfig()
    {
        InitializeComponent();
        DataContext = new BaseModel();
    }

    private void btnAddUnit_Click(object sender, RoutedEventArgs e)
    {
        var tmpList = grdUnitInfo.ItemsSource as ObservableCollection<UnitModel>;
        tmpList?.Add(new UnitModel
        {
            Code = 0,
            Name = LocalizationManager.Instance.Translate("单位名称"),
            Material = LocalizationManager.Instance.Translate("材料")
        });
    }

    private void btnDelUnit_Click(object sender, RoutedEventArgs e)
    {
        var tmpList = grdUnitInfo.ItemsSource as ObservableCollection<UnitModel>;
        if (tmpList == null || tmpList.Count == 0) return;
        var tmpUnit = grdUnitInfo.SelectedItem as UnitModel;
        if (tmpUnit == null) return;

        Message.Show(
            LocalizationManager.Instance.Translate("是否删除") + $" '{tmpUnit.Name}' ?",
            LocalizationManager.Instance.Translate("删除"),
            this, MessageType.Question,
            () => tmpList.Remove(tmpUnit));
    }

    private void btnClose_Click(object sender, RoutedEventArgs e) => Close();
}
