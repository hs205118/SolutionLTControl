using LiveChartsCore.Drawing;
using LiveChartsCore.SkiaSharpView.Painting;
using LiveChartsCore.SkiaSharpView;
using LiveChartsCore;
using SkiaSharp;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using LTCore.Model;
using LTCore;
using LTBLL;
using LTBLL.Utils;
using LTBLL.DataSave;
using System.Collections;
using LiveChartsCore.Defaults;
using LiveChartsCore.Kernel;
using Dm;
using System.Drawing;
using System.Reflection;
using System.ComponentModel;
using System.Windows;

namespace LTBLL
{

    public class MainPanelModel2 : BaseModel
    {
        public Action<string> ShowMsgHandler;
        private static object _lockObj = new object();
        private static List<string> CurrDeviceIdList { get; set; } = new List<string>();

        public static List<string> GetCurrDevIdList()
        {
            lock (_lockObj)
            {
                return CurrDeviceIdList.ToList();
            }
        }



        #region 控制器
        //数据库
        public DataSaveManagerSqlite SqlMgr;
        LTCore.Manage mgr;
        public LogHandler? LogInvoke;
        public Action scanComplete;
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
                        RemoveDev(curInsertRemove);
                        //如果是code变化，则线条不移除
                        if (!curInsertRemove.IsCodeChange)
                        {
                            RemoveChartSeries(curInsertRemove.DeviceId);
                        }

                        RemoveDevGridList(curInsertRemove);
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
                    NewData(curNewData); //界面显示
                    AddChartSeries(curNewData); //图表显示
                    SqlMgr.Add(curNewData); //入库
                    lock (_lockObj)
                    {
                        if (!CurrDeviceIdList.Contains(curNewData.DeviceId))
                        {
                            CurrDeviceIdList.Add(curNewData.DeviceId);
                        }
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

        #endregion

        #region 数据处理
        public ObservableCollection<ShowValueModel> PanelItem { get; set; } = new ObservableCollection<ShowValueModel>();

        #region 新增
        public void NewData(ModelNewDataParam curNewData)
        {


            var com = PanelItem.Where(s => s.DevId == curNewData.DeviceId).FirstOrDefault();
            if (com != null)
            {
                // com.DevId = curNewData.DeviceId;
                com.DevName = curNewData.DeviceName;
                com.DevCode = curNewData.DeviceCode;
                com.CurrValue = curNewData.ShowValue;
                com.CurrUnit = curNewData.UnitName;
                com.Material = curNewData.Material;
            }
            else
            {
                com = new ShowValueModel();
                com.DevId = curNewData.DeviceId;
                com.DevName = curNewData.DeviceName;
                com.DevCode = curNewData.DeviceCode;
                com.ComName = curNewData.PortName;
                com.CurrUnit = curNewData.UnitName;
                com.CurrValue = curNewData.ShowValue;
                com.Material = curNewData.Material;

                PanelItem.Add(com);
            }

            //DataGrid必须用线程更新
            Application.Current?.Dispatcher?.BeginInvoke(() =>
            {
                AddNewRow(curNewData);
            });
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
            //使用ocm作为唯判断依据
            var devid = dev.DeviceId;

            var item = PanelItem.Where(s => s.DevId == devid).FirstOrDefault();
            if (item != null)
            {
                PanelItem.Remove(item);
            }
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
                int nMaxCount = 5;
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
                        Name = item.Material,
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
                        curMS.Name = item.Material;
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
                    int nMin =currS. _LineMaxCurrentPointCount -currS. _LineMaxShowPointCount;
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
}
