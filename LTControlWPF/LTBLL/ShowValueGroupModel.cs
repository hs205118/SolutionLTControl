using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Collections.Specialized;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{
    public class ShowValueGroupModel : BaseModel
    {

        private string _groupName;

        private ObservableCollection<ShowValueModel> _allValuesInOneFlatList;
        public ObservableCollection<ShowValueModel> AllValuesInOneFlatList
        {
            get => _allValuesInOneFlatList;
            set
            {
                if (SetProperty(ref _allValuesInOneFlatList, value))
                {
                    OnPropertyChanged(nameof(RowCount));
                    OnPropertyChanged(nameof(ColumnCount));
                }
            }
        }
        public string GroupName { get => _groupName; set => SetProperty(ref _groupName, value); }
        public void RefreshLocalization(int nGroupNumber)
        {
            GroupName = LocalizationManager.Instance.Translate("组{0}", nGroupNumber);
        }
        /// <summary>
        /// 最多6个设备，2行3列
        /// 1/2. 1行2列
        /// 3/4. 2行2列
        /// 5/6. 2行3列
        /// </summary>

        public int MaxGroupDeviceCount { get; set; } = 6;

        public void Add(ShowValueModel vFind)
        {
            AllValuesInOneFlatList.Add(vFind);
            UpdateRowColCount();
        }

        public void Remove(int nDeviceIndex)
        {
            AllValuesInOneFlatList.RemoveAt(nDeviceIndex);
            UpdateRowColCount();
        }

        private void UpdateRowColCount()
        {
            if (AllValuesInOneFlatList.Count < 3)
            {
                RowCount = 1;
                ColumnCount = AllValuesInOneFlatList.Count;
            }
            else if (AllValuesInOneFlatList.Count < 5)
            {
                RowCount = 2;
                ColumnCount = 2;
            }
            else if (AllValuesInOneFlatList.Count < 6)
            {
                RowCount = 2;
                ColumnCount = 3;
            }
        }

        private int _rowCount;
        public int RowCount
        {
            get => _rowCount;
            set => SetProperty(ref _rowCount, value);
        }

        private int _columnCount = 0; // 默认3列
        public int ColumnCount
        {
            get => _columnCount;
            set => SetProperty(ref _columnCount, value);
        }


        public ShowValueGroupModel()
        {
            AllValuesInOneFlatList = new ObservableCollection<ShowValueModel>();
        }

        public int GetTotalGrid()
        {
            return AllValuesInOneFlatList.Count;
        }
    }
}
