using System.Windows;
using Dm;
using LiveChartsCore;
using LiveChartsCore.Defaults;
using LiveChartsCore.Drawing;
using LiveChartsCore.Kernel;
using LiveChartsCore.SkiaSharpView;
using LiveChartsCore.SkiaSharpView.Painting;
using LTBLL;
using LTBLL.DataSave;
using LTBLL.Utils;
using LTCore;
using LTCore.Model;
using SkiaSharp;
using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Drawing;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{

    public delegate void LogHandler(EnumMessageType eType, string strLog);

    public class MainPanelModel : BaseModel
    {
        public Action<string> ShowMsgHandler;
        private static object _lockObj = new object();
        private static List<string> CurrDeviceIdList { get; set; } = new List<string>();
        private static HashSet<byte> CurrDeviceCodeSet { get; set; } = new HashSet<byte>();

        public static List<string> GetCurrDevIdList()
        {
            lock (_lockObj)
            {
                return CurrDeviceIdList.ToList();
            }
        }

        public static HashSet<byte> GetCurrDevCodeSet()
        {
            lock (_lockObj)
            {
                return CurrDeviceCodeSet.ToHashSet();
            }
        }

        #region 控制器
        //数据库
        public DataSaveManagerSqlite SqlMgr;
        LTCore.Manage mgr;
        public LogHandler? LogInvoke;
        public Action scanComplete;

        /// <summary>
        /// 主页解析后的数据同步事件（供看板绑定串口设备使用，不影响主页逻辑）
        /// </summary>
        public event Action<ModelNewDataParam>? DashboardDataSync;

        private static void RunOnUiThread(Action action)
        {
            void SafeAction()
            {
                try
                {
                    action();
                }
                catch (Exception ex)
                {
                    LogWriter.W(ex.ToString());
                }
            }

            var dispatcher = Application.Current?.Dispatcher;
            if (dispatcher == null || dispatcher.CheckAccess())
            {
                SafeAction();
                return;
            }

            dispatcher.BeginInvoke(SafeAction);
        }

        public void StartMonitoring(Func<bool> funcStop)
        {
            SqlMgr = new DataSaveManagerSqlite();

            mgr = new Manage((ModelPortInsertRemovParam curInsertRemove) =>
            {
                //Console.WriteLine((curInsertRemove.IsInsert ? "插入" : "拔出")
                //    + "设备‘" + curInsertRemove.DeviceName + "’，端口："
                //    + curInsertRemove.PortName);

                //移除
                try
                {
                    if (!curInsertRemove.IsInsert)
                    {
                        RunOnUiThread(() =>
                        {
                            //code变化也移除设备
                            RemoveDev(curInsertRemove);

                            //如果是code变化，则线条不移除
                            if (!curInsertRemove.IsCodeChange)
                            {
                                RemoveChartSeries(curInsertRemove.DeviceId);
                            }

                            RemoveDevGridList(curInsertRemove);
                        });
                        lock (_lockObj)
                        {
                            if (CurrDeviceIdList.Contains(curInsertRemove.DeviceId))
                            {
                                CurrDeviceIdList.Remove(curInsertRemove.DeviceId);
                            }
                        }
                    }
                }
                catch (Exception ex)
                {
                    LogWriter.W(ex.Message);
                    ShowMsgHandler?.Invoke(ex.Message);
                }
                return true;
            }, (ModelNewDataParam curNewData) =>
            {
                try
                {
                    var vFind = Config.DevList.FirstOrDefault(s => s.Code == curNewData.DeviceCode);
                    if (vFind != null)
                    {

                        #region  用于控制忽略最大值最小值

                        if ((vFind.IgMaxEanble && curNewData.Value > vFind.IgMaxValue) || (vFind.IgMinEanble && curNewData.Value < vFind.IgMinValue))
                        {
                            return true;
                        }
                        #endregion

                        #region 对接收的数据进行多语言处理
                        //如果当前语言不是中文，则需要做个转换
                        if (Config.Cfg.CurrLanguage.Code != "zh")
                        {
                            curNewData.DeviceName = vFind.DevName2;
                            var vFindUnit = vFind.UnitLst.FirstOrDefault(s => s.Code == curNewData.UnitCode);
                            if (vFindUnit != null)
                            {
                                curNewData.UnitName = vFindUnit.Name2;
                                curNewData.Material = vFindUnit.Material2;
                            }
                        }
                        #endregion
                    }



                    //Console.WriteLine("新的数据：" + curNewData.DeviceName);
                    RunOnUiThread(() =>
                    {
                        NewData(curNewData); //界面显示
                        AddChartSeries(curNewData); //图表显示
                        DashboardDataSync?.Invoke(curNewData);
                    });
                    SqlMgr.Add(curNewData); //入库
                    lock (_lockObj)
                    {
                        if (!CurrDeviceIdList.Contains(curNewData.DeviceId))
                        {
                            CurrDeviceIdList.Add(curNewData.DeviceId);
                        }
                        CurrDeviceCodeSet.Add(curNewData.DeviceCode);
                    }
                }
                catch (Exception ex)
                {
                    LogWriter.W(ex.Message);
                    ShowMsgHandler?.Invoke(ex.Message);
                }
                return true;

            }, (EnumMessageType eType, string strLog) =>
            {

                LogWriter.W(eType, strLog);

                if (Application.Current?.Dispatcher?.CheckAccess() ?? true)
                {
                    LogInvoke?.Invoke(eType, strLog);
                }
                else
                {
                    Application.Current?.Dispatcher?.BeginInvoke(() =>
                    {
                        LogInvoke?.Invoke(eType, strLog);
                    });
                }
            });
            mgr.Start(new ModelStartParam()
            {
                DeviceConfg = Config.BLLDevModelToCoreDevModel(),
                OnePacketTimeSecond = Config.Cfg.OnePacketTimeHour * 3600 + Config.Cfg.OnePacketTimeminute * 60 + Config.Cfg.OnePacketTimeSecond

            }, funcStop, scanComplete);
        }
        public void StopMonitoring()
        {
            try
            {
                mgr?.Stop();
            }
            catch (Exception ex)
            {
                LogWriter.W(ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
        }

        public void ReScanPort(Func<bool> funcStop)
        {
            try
            {
                mgr?.ScanAagain(funcStop, scanComplete);
            }
            catch (Exception ex)
            {
                LogWriter.W(ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
        }

        public void UpdateOnePacketTimeSecond()
        {
            try
            {
                int second = Config.Cfg.OnePacketTimeHour * 3600 + Config.Cfg.OnePacketTimeminute * 60 + Config.Cfg.OnePacketTimeSecond;
                mgr?.UpdateOnePacketTimeSecond(second);
            }
            catch (Exception ex)
            {
                LogWriter.W("UpdateOnePacketTimeSecond：" + ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
        }

        public void Pause()
        {
            try
            {
                mgr?.Pause();
            }
            catch (Exception ex)
            {
                LogWriter.W("Pause：" + ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
        }
        public void Restart()
        {
            try
            {
                mgr?.Continue();
            }
            catch (Exception ex)
            {
                LogWriter.W("Continue：" + ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
        }

        //public string SendMessage(string devId, string dataStr)
        //{
        //    return mgr?.SendData(devId, dataStr);
        //}


        public List<string>? GetPorts()
        {
            try
            {
                return mgr?.GetPortList();
            }
            catch (Exception ex)
            {
                LogWriter.W("GetPortList：" + ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
            return null;
        }

        public void SendMessage(string com, int baudRate, string dataStr, Action<bool, string> result)
        {
            try
            {
                mgr?.SendData(com, baudRate, dataStr, result);
            }
            catch (Exception ex)
            {
                LogWriter.W("SendData：" + ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
        }


        public void ManualConnect(string com, int baudRate, Func<bool> funStop, Action<bool> actionContentFinsh)
        {
            try
            {
                mgr?.ManualConnect(com, baudRate, funStop, actionContentFinsh);
            }
            catch (Exception ex)
            {
                LogWriter.W("ManualConnect：" + ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
        }

        public void ReleasePort(string portName)
        {
            try
            {
                mgr?.ReleasePort(portName);
            }
            catch (Exception ex)
            {
                LogWriter.W("ReleasePort：" + ex.Message);
                ShowMsgHandler?.Invoke(ex.Message);
            }
        }

        /// <summary>
        /// 获取指定串口在主页数据列表中的最近记录（供看板同步）
        /// </summary>
        public List<ListItemModel> GetRecentRowsByPort(string portName, int maxCount = 10)
        {
            if (string.IsNullOrWhiteSpace(portName))
            {
                return new List<ListItemModel>();
            }

            lock (_LockDataGroups)
            {
                var group = DataGroups.FirstOrDefault(g =>
                    g.PortName != null
                    && g.PortName.Equals(portName, StringComparison.OrdinalIgnoreCase));
                if (group == null)
                {
                    return new List<ListItemModel>();
                }

                return group.Items.Take(maxCount).ToList();
            }
        }

        /// <summary>
        /// 获取指定串口在主页实时面板中的当前值（供看板同步）
        /// </summary>
        public ShowValueModel? GetLiveValueByPort(string portName)
        {
            if (string.IsNullOrWhiteSpace(portName))
            {
                return null;
            }

            foreach (var group in PanelItem)
            {
                var found = group.AllValuesInOneFlatList.FirstOrDefault(v =>
                    v.ComName != null
                    && v.ComName.Equals(portName, StringComparison.OrdinalIgnoreCase));
                if (found != null)
                {
                    return found;
                }
            }

            return null;
        }

        public HashSet<byte> GetDisplayedDeviceCodes()
        {
            var codes = new HashSet<byte>();
            foreach (var group in PanelItem)
            {
                foreach (var item in group.AllValuesInOneFlatList)
                {
                    if (item.DevCode > 0)
                    {
                        codes.Add((byte)item.DevCode);
                    }
                }
            }

            lock (_lockObj)
            {
                foreach (var code in CurrDeviceCodeSet)
                {
                    codes.Add(code);
                }
            }

            return codes;
        }

        #endregion

        #region 数据处理
        public ObservableCollection<ShowValueGroupModel> PanelItem { get; set; } = new ObservableCollection<ShowValueGroupModel>();


        #region 新增
        protected void CovertValueModel(ShowValueModel curModel, ModelNewDataParam curNewData)
        {
            curModel.DevId = curNewData.DeviceId;
            curModel.DevName = curNewData.DeviceName;
            curModel.DevCode = curNewData.DeviceCode;
            curModel.CurrValue = curNewData.ShowValue;
            curModel.CurrUnit = curNewData.UnitName;
            curModel.Material = curNewData.Material;
            curModel.ComName = curNewData.PortName;

            curModel.ColorBrush = GetValueColor(curModel);
        }

        private string GetValueColor(ShowValueModel curModel)
        {
            var d = Config.DevList.Where(s => s.Code == curModel.DevCode).FirstOrDefault();
            if (d == null)
            {
                return "#000000";
            }

            if (d.EnableMaxAlarm && d.MaxValue <= double.Parse(curModel.CurrValue))
            {
                return d.MaxAlarmColor;
            }

            if (d.EnableMinAlarm && d.MinValue >= double.Parse(curModel.CurrValue))
            {
                return d.MinAlarmColor;
            }
            return "#000000";
        }
        public void NewData(ModelNewDataParam curNewData)
        {
            #region 刷新右边DataGrid
            var dispatcher = Application.Current?.Dispatcher;
            if (dispatcher == null || dispatcher.CheckAccess())
            {
                AddNewRow(curNewData);
            }
            else
            {
                dispatcher.BeginInvoke(() => AddNewRow(curNewData));
            }
            #endregion

            #region 显示左上角的实时数据
            foreach (var curGroup in PanelItem)
            {
                for (int nRowIndex = 0; nRowIndex < curGroup.AllValuesInOneFlatList.Count; nRowIndex++)
                {
                    var vCurRow = curGroup.AllValuesInOneFlatList;
                    var vFind = vCurRow.FirstOrDefault(s => s.DevId == curNewData.DeviceId)
                        ?? vCurRow.FirstOrDefault(s =>
                            s.ComName == curNewData.PortName
                            && string.IsNullOrEmpty(s.DevId));
                    if (vFind != null)
                    {
                        //更新模型
                        CovertValueModel(vFind, curNewData);
                        return;
                    }
                }
            }

            //如果没有找到，则添加新的模型
            //如果没有组，则添加一个组
            int nAllTotal = PanelItem.Sum(s => s.GetTotalGrid());
            if (nAllTotal % 6 == 0)
            {
                int nGroupCount = nAllTotal / 6 + 1;
                PanelItem.Add(new ShowValueGroupModel()
                {
                    GroupName = LocalizationManager.Instance.Translate("组{0}", nGroupCount),
                });
            }

            #region 添加模型
            {
                ShowValueModel vFind = new ShowValueModel();
                CovertValueModel(vFind, curNewData);
                //找到最后一组
                var curGroup = PanelItem.LastOrDefault();
                curGroup.Add(vFind);
            }
            #endregion
            #endregion
            return;

        }
        public void RefreshLocalization()
        {
            for (int nIndex = 0; nIndex < PanelItem.Count; nIndex++)
            {
                var item = PanelItem[nIndex];
                item.RefreshLocalization(nIndex + 1);
            }
        }
        #endregion

        #region 移除
        #region 移除右边Grid的list
        public void RemoveDevGridList(ModelPortInsertRemovParam dev)
        {
            lock (_LockDataGroups)
            {
                var vFind = DataGroups.FirstOrDefault(s => s.DeviceId == dev.DeviceId);
                if (vFind != null)
                {
                    DataGroups.Remove(vFind);
                }

            }
        }
        #endregion

        public void RemoveDev(ModelPortInsertRemovParam dev)
        {
            int nFindGroupIndex = -1;
            int nFindDevIndex = -1;
            #region 先找到移除在哪个组哪个设备
            for (int nIndex = 0; nIndex < PanelItem.Count; nIndex++)
            {
                //先找到移除在哪个组
                var curGroup = PanelItem[nIndex];
                #region 先找到移除在哪个组
                for (int nDevIndex = 0; nDevIndex < curGroup.AllValuesInOneFlatList.Count; nDevIndex++)
                {
                    if (curGroup.AllValuesInOneFlatList[nDevIndex].DevId == dev.DeviceId)
                    {
                        nFindDevIndex = nDevIndex;
                        break;
                    }
                }
                if (nFindDevIndex < 0)
                {
                    break;
                }
                #endregion

                nFindGroupIndex = nIndex;
            }
            if (nFindGroupIndex < 0 || nFindDevIndex < 0)
            {
                //没有找到要移除的设备
                //理论上不应该出现这种情况
                return;
            }
            #endregion

            #region 找到了要移除的设备在这个组则移除该设备并且将后面的设备往前移动
            {
                var curGroup = PanelItem[nFindGroupIndex];
                curGroup.Remove(nFindDevIndex);
            }
            #endregion

            #region 如果所有设备都移除了则删除这个组
            if (PanelItem[nFindGroupIndex].AllValuesInOneFlatList.Count == 0)
            {
                PanelItem.RemoveAt(nFindGroupIndex);
            }
            #endregion

            ////使用ocm作为唯判断依据
            //var devid = dev.DeviceId;

            //int gpIdx = -1;
            //#region 组内移动
            //foreach (var grp in PanelItem)
            //{
            //    if (grp.V1?.DevId == devid)
            //    {
            //        grp.V1 = grp.V2;
            //        grp.V2 = grp.V3;
            //        grp.V3 = grp.V4;
            //        grp.V4 = grp.V5;
            //        grp.V5 = grp.V6;
            //        grp.V6 = null;

            //        gpIdx++;
            //        break;
            //    }
            //    else if (grp.V2?.DevId == devid)
            //    {
            //        grp.V2 = grp.V3;
            //        grp.V3 = grp.V4;
            //        grp.V4 = grp.V5;
            //        grp.V5 = grp.V6;
            //        grp.V6 = null;

            //        gpIdx++;
            //        break;
            //    }
            //    else if (grp.V3?.DevId == devid)
            //    {
            //        grp.V3 = grp.V4;
            //        grp.V4 = grp.V5;
            //        grp.V5 = grp.V6;
            //        grp.V6 = null;

            //        gpIdx++;
            //        break;
            //    }
            //    else if (grp.V4?.DevId == devid)
            //    {
            //        grp.V4 = grp.V5;
            //        grp.V5 = grp.V6;
            //        grp.V6 = null;

            //        gpIdx++;
            //        break;
            //    }
            //    else if (grp.V5?.DevId == devid)
            //    {
            //        grp.V5 = grp.V6;
            //        grp.V6 = null;

            //        gpIdx++;
            //        break;
            //    }
            //    else if (grp.V6?.DevId == devid)
            //    {
            //        grp.V6 = null;

            //        gpIdx++;
            //        break;
            //    }
            //}
            //#endregion

            //if (gpIdx < 0)
            //    return;

            //#region  组间移动
            //for (var i = gpIdx; i < PanelItem.Count - 1; i++)
            //{
            //    var j = i + 1;

            //    PanelItem[i].V4 = PanelItem[j].V1;
            //    PanelItem[j].V1 = PanelItem[j].V2;
            //    PanelItem[j].V2 = PanelItem[j].V3;
            //    PanelItem[j].V3 = PanelItem[j].V4;
            //    PanelItem[j].V4 = PanelItem[j].V5;
            //    PanelItem[j].V5 = PanelItem[j].V6;
            //    PanelItem[j].V6 = null;
            //}

            //if (PanelItem[PanelItem.Count - 1].V1 == null &&
            //    PanelItem[PanelItem.Count - 1].V2 == null &&
            //    PanelItem[PanelItem.Count - 1].V3 == null &&
            //    PanelItem[PanelItem.Count - 1].V4 == null &&
            //    PanelItem[PanelItem.Count - 1].V5 == null &&
            //    PanelItem[PanelItem.Count - 1].V6 == null)
            //{
            //    PanelItem.RemoveAt(PanelItem.Count - 1);
            //}
            //#endregion
        }

        #endregion

        #endregion

        #region GridView数据

        // 存储所有DataGrid，以ID为Key
        private Dictionary<string, System.Windows.Controls.DataGrid> dataGridMap = new Dictionary<string, System.Windows.Controls.DataGrid>();

        // 存储每个DataGrid对应的数据集合
        private Dictionary<string, ObservableCollection<ListItemModel>> dataSources = new Dictionary<string, ObservableCollection<ListItemModel>>();
        public ObservableCollection<DataGroup> DataGroups { get; set; } = new();

        protected object _LockDataGroups = new object();
        public void AddNewRow(ModelNewDataParam curNewData)
        {
            if (string.IsNullOrWhiteSpace(curNewData.DeviceId))
                return;
            lock (_LockDataGroups)
            {
                string strNewGroupName = curNewData.DeviceName + "[" + curNewData.PortName + "]";
                var group = DataGroups.FirstOrDefault(g => g.PortName == curNewData.PortName);
                if (group == null)
                {
                    group = new DataGroup
                    {
                        DeviceId = curNewData.DeviceId
                        ,
                        GroupName = strNewGroupName
                        ,
                        PortName = curNewData.PortName
                    };
                    DataGroups.Add(group);
                }
                else
                {
                    if (group.GroupName != strNewGroupName)
                    {
                        group.GroupName = strNewGroupName;
                    }
                }

                group.Items.Insert(0, new ListItemModel
                {
                    Stime = DateTime.Now,
                    Com = curNewData.PortName,
                    DevName = curNewData.DeviceName,
                    Value = curNewData.ShowValue,
                    UnitName = curNewData.UnitName,
                    Material = curNewData.Material
                });

                //只显示最大5条数据
                int nMaxCount = 20;
                for (int nIndex = group.Items.Count - 1; nIndex >= nMaxCount; nIndex--)
                {
                    group.Items.RemoveAt(nIndex);
                }
            }
        }
        #endregion

        #region 图表统计


        public ObservableCollection<ShowValueChartGroupItem> ChartGroups { get; set; } = new ObservableCollection<ShowValueChartGroupItem>();


        protected object _LockDrawLinePoint = new object();
        private void AddChartSeries(ModelNewDataParam item)
        {
            lock (_LockDrawLinePoint)
            {
                var vNewData = new ModeLineSeriesData()
                {
                    Value = item.Value,
                    Label = item.CreateTime.ToString("HH:mm:ss")
                };

                var currS = ChartGroups.Where(s => s.DeviceId == item.DeviceId).FirstOrDefault();

                #region 线不存在，先添加线
                if (currS == null)
                {
                    var groupitem = new ShowValueChartGroupItem();
                    groupitem.DeviceId = item.DeviceId;
                    groupitem.DeviceName = item.DeviceName;
                    ChartGroups.Add(groupitem);

                    //如果是一条新的线，则获取当前应该从哪里开始
                    int nMaxCount = 0;
                    foreach (MyLineSeries curS in groupitem.VictorySeries)
                    {
                        int count = curS.StartXIndex + (curS.Values is ICollection collection ? collection.Count : 0);
                        if (nMaxCount < count)
                        {
                            nMaxCount = count;
                        }
                    }

                    var curNewSeries = new MyLineSeries
                    {
                        Values = new ObservableCollection<ModeLineSeriesData>()
                        { },
                        Name = item.Material + "(" + item.UnitName + ")",
                        Stroke = new SolidColorPaint(SKColor.Parse("#AAD197")),
                        Fill = new SolidColorPaint(SKColor.Empty),
                        //GeometryStroke=new SolidColorPaint(SKColor.Parse("#AAD197")),
                        //GeometryFill=new SolidColorPaint(SKColor.Parse("#AAD197")),
                        GeometrySize = 2,
                        Tag = item.DeviceId,
                        StartXIndex = nMaxCount
                    };
                    curNewSeries.Mapping = (data, index) =>
                    {
                        return new Coordinate(
                               x: curNewSeries.StartXIndex + index,
                              y: data.Value
                          );
                    };
                    groupitem.VictorySeries.Add(curNewSeries);

                    if (groupitem._LineMaxCurrentPointCount < 1)
                    {
                        groupitem._LineMaxCurrentPointCount = 1;
                    }

                    currS = groupitem;
                }
                #endregion

                #region 添加完线后，开始加这个点，设置的values为空
                {
                    if (currS.DeviceName != item.DeviceName)
                    {
                        currS.DeviceName = item.DeviceName;
                    }

                    var curMS = currS?.VictorySeries[0] as MyLineSeries; ;
                    if (curMS.Name != item.Material)
                    {
                        //更新名字，切换语言的时候
                        curMS.Name = item.Material + "(" + item.UnitName + ")";
                    }
                    if (curMS.Values is ObservableCollection<ModeLineSeriesData> existingValues)
                    {
                        existingValues.Add(vNewData);
                        int nActualCount = existingValues.Count + curMS.StartXIndex;
                        if (currS._LineMaxCurrentPointCount < nActualCount)
                        {
                            currS._LineMaxCurrentPointCount = nActualCount;
                        }
                    }
                }
                #endregion

                #region 更新当前最大最小值，去只显示部分点
                {
                    int nMin = currS._LineMaxCurrentPointCount - currS._LineMaxShowPointCount;
                    nMin = nMin < 0 ? 0 : nMin;
                    int nMax = currS._LineMaxCurrentPointCount;
                    currS.VictoryXAxes[0].MinLimit = nMin;
                    currS.VictoryXAxes[0].MaxLimit = nMax;
                    int nTempLabel = currS.VictoryXAxes[0].Labels.Count + 1;
                    if (nTempLabel % 10 != 0)
                    {
                        //数字太多挤到一起了，所以只有10个的，才显示真实数字，其他的显示1，2，3
                        nTempLabel = nTempLabel % 10;
                    }
                    currS.VictoryXAxes[0].Labels.Add(nTempLabel.ToString());
                }
                #endregion
            }
        }

        private void RemoveChartSeries(string devid)
        {
            var currS = ChartGroups.Where(s => s.DeviceId == devid).FirstOrDefault();
            if (currS != null)
            {
                ChartGroups.Remove(currS);
            }
        }


        #endregion

    }
    public class DataGroup : BaseModel
    {
        private string _groupName;
        public string DeviceId { get; set; }

        public string PortName { get; set; }

        public string GroupName
        {
            get => _groupName;
            set => SetProperty(ref _groupName, value);
        }
        public ObservableCollection<ListItemModel> Items { get; set; } = new();
    }
    public class ModeLineSeriesData
    {
        public double Value { get; set; }
        public string Label { get; set; }
    }

    public class MyLineSeries : LineSeries<ModeLineSeriesData>
    {
        /// <summary>
        /// X轴开始Index
        /// </summary>
        public int StartXIndex { get; set; } = 0;

        public override string GetSecondaryToolTipText(ChartPoint point)
        {
            if (point.Context.DataSource is ModeLineSeriesData data)
                return data.Label;

            return base.GetSecondaryToolTipText(point);
        }
    }
}
