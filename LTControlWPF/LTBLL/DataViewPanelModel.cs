using Dm.util;
using LiveChartsCore.Defaults;
using LTBLL.DataSave;
using LTCore.Model;
using Microsoft.Data.SqlClient;
using MiniExcelLibs;
using SqlSugar;
using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Data;
using System.Linq;
using System.Management;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{
    public class DataViewPanelModel : BaseModel
    {

        DataSaveManagerSqlite dsWD;

        public void IniteDataUI()
        {
            dsWD = new DataSaveManagerSqlite();
            Query(null, null, "");
        }

        #region GridView数据
        public ObservableCollection<DataBaseDetialsModel> RawData { get; set; } = new ObservableCollection<DataBaseDetialsModel>();
        private ObservableCollection<DataBaseDetialsModel> _gridData;
        public ObservableCollection<DataBaseDetialsModel> GridData { get => _gridData; set => SetProperty(ref _gridData, value); }


        public void Query(DateTime? from, DateTime? to, string? param)
        {
            var tmps = dsWD.QueryDataFromMultipleDBs(from, to, param, MainPanelModel.GetCurrDevIdList());
            var dicmap = _DataExportManager.GroupDBDetials(tmps);

            var tmpBuffer = new List<DataBaseDetialsModel>();
            foreach (var tmp in dicmap)
            {
                tmpBuffer.AddRange(tmp.Value);
            }

            RawData = new ObservableCollection<DataBaseDetialsModel>(tmpBuffer);
            GridData = new ObservableCollection<DataBaseDetialsModel>(tmpBuffer);

        }

        DataExportManager _DataExportManager = new DataExportManager();
        public void Export(DateTime? from, DateTime? to, string? param, string? DirPath, List<string>? liDeviceId)
        {
            _DataExportManager.Export(from, to, param, DirPath, liDeviceId);    
        }

        
        #endregion
    }
}
