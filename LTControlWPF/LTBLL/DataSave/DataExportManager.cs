using Dm.util;
using LTCore.Model;
using MiniExcelLibs;
using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL.DataSave
{
    public class DataExportManager
    {
        protected DataSaveManagerSqlite dsWD = new DataSaveManagerSqlite();
        public string Export(DateTime? from, DateTime? to, string? param, string? DirPath
            , List<string>? liDeviceId)
        {
            var tmps = dsWD.QueryDataFromMultipleDBs(from, to, param, liDeviceId);
            if (tmps.Count == 0)
            {
                return "没有可导出的数据";
            }
            var groupsData = GroupDBDetials(tmps);



            foreach (var tmp in groupsData)
            {
                DataTable dt = new DataTable();
                dt.Columns.Add(LocalizationManager.Instance.Translate("序号"), typeof(string));
                dt.Columns.Add(LocalizationManager.Instance.Translate("设备"), typeof(string));
                // dt.Columns.Add(LocalizationManager.Instance.Translate("设备编码"), typeof(string));

                dt.Columns.Add(LocalizationManager.Instance.Translate("生成时间"), typeof(string));
                //dt.Columns.Add(LocalizationManager.Instance.Translate("COM"), typeof(string));

                dt.Columns.Add(LocalizationManager.Instance.Translate("值"), typeof(string));
                dt.Columns.Add(LocalizationManager.Instance.Translate("材料"), typeof(string));
                dt.Columns.Add(LocalizationManager.Instance.Translate("单位"), typeof(string));
                // dt.Columns.Add(LocalizationManager.Instance.Translate("单位编码"), typeof(string));
                int nSeqId = 0;

                foreach (var t in tmp.Value)
                {
                    nSeqId++;
                    dt.Rows.Add(new string[] {
                        nSeqId.toString(),
                        t.DeviceName,
                      //  t.DeviceCode,
                        t.CreateTime,
                        t.Value,
                        t.Material,
                        t.UnitName,
                       // t.UnitCode
                   });
                }

                var filepath = System.IO.Path.Combine(DirPath, tmp.Key.replace(":", "").replace(" ", "") + ".xlsx");

                MiniExcel.SaveAs(path: filepath, value: dt, overwriteFile: true, excelType: ExcelType.XLSX);
            }
            return "";
        }


        public string ExportSignalFile(DateTime? from, DateTime? to, string? param, string? strFileDir
             , List<string>? liDeviceId)
        {
            try
            {
                //, MainPanelModel.GetCurrDevIdList()
                var tmps = dsWD.QueryDataFromMultipleDBs(from, to, param, liDeviceId);
                if (tmps.Count == 0)
                {
                    return "没有可导出的数据";
                }
                var groupsData = GroupDBDetials(tmps);
                //开始分组
                //端口相同，设备code相同的，放到一个文件
                //一个文件中，根据id再分成不同sheet页
                //COM,设备code，数据
                List<Tuple<string, string, DataSet>> liDataFiles = new List<Tuple<string, string, DataSet>>() { };
                #region 构造数据
                foreach (var curGroup in groupsData)
                {
                    if (curGroup.Value.Count <= 0)
                    {
                        //没有数据的，直接忽略
                        continue;
                    }

                    //获取这个的Com和设备编号
                    var vFirstData = curGroup.Value[0];

                    //获取对应的dataset
                    var vFindDataSet =
                        liDataFiles.Find(s => s.Item1 == vFirstData.PortName
                            && s.Item2 == vFirstData.DeviceCode
                        );
                    if(vFindDataSet == null)
                    {
                        vFindDataSet = new Tuple<string, string, DataSet>
                            (vFirstData.PortName, vFirstData.DeviceCode, new DataSet()) { };
                        liDataFiles.Add(vFindDataSet);
                    }

                    var ds = vFindDataSet.Item3;

                    #region 添加一个Sheet的数据
                    {
                        DataTable dt = new DataTable();
                        dt.TableName = 
                            (ds.Tables.Count + 1).ToString()
                            + "_" + vFirstData.UnitCode
                            + "_" + DateTime.Parse(vFirstData.CreateTime).ToString("yyyyMMdd")
                            ;
                        dt.Columns.Add(LocalizationManager.Instance.Translate("序号"), typeof(string));
                        dt.Columns.Add(LocalizationManager.Instance.Translate("设备"), typeof(string));
                        // dt.Columns.Add(LocalizationManager.Instance.Translate("设备编码"), typeof(string));

                        dt.Columns.Add(LocalizationManager.Instance.Translate("生成时间"), typeof(string));
                        //dt.Columns.Add(LocalizationManager.Instance.Translate("COM"), typeof(string));

                        dt.Columns.Add(LocalizationManager.Instance.Translate("值"), typeof(string));
                        dt.Columns.Add(LocalizationManager.Instance.Translate("材料"), typeof(string));
                        dt.Columns.Add(LocalizationManager.Instance.Translate("单位"), typeof(string));
                        // dt.Columns.Add(LocalizationManager.Instance.Translate("单位编码"), typeof(string));
                        int nSeqId = 0;

                        foreach (var t in curGroup.Value)
                        {
                            nSeqId++;
                            dt.Rows.Add(new string[] {
                        nSeqId.toString(),
                        t.DeviceName,
                      //  t.DeviceCode,
                        t.CreateTime,
                        t.Value,
                        t.Material,
                        t.UnitName,
                       // t.UnitCode
                   });
                        }
                        ds.Tables.Add(dt);
                    }
                    #endregion
                }
                #endregion

                #region 存储到文件
                string strDateTime = DateTime.Now.ToString("yyyyMMddHHmmss");
                foreach(var curDataFile in liDataFiles)
                {
                    string strFilePath = strFileDir + "\\"
                        + strDateTime + "_" + curDataFile.Item2 + "_" + curDataFile.Item1 + ".xlsx";
                    
                    MiniExcel.SaveAs(path: strFilePath, value: curDataFile.Item3
                        , overwriteFile: true, excelType: ExcelType.XLSX);
                }
                #endregion

            }
            catch (Exception ex)
            {
                return "异常：" + ex.Message;

            }
            return "";
        }


        public Dictionary<string, List<DataBaseDetialsModel>> GroupDBDetials(List<ModelNewDataParam> src)
        {
            Dictionary<string, List<DataBaseDetialsModel>> buffDic = new Dictionary<string, List<DataBaseDetialsModel>>();
            Dictionary<string, List<DataBaseDetialsModel>> tagDic = new Dictionary<string, List<DataBaseDetialsModel>>();
            foreach (var item in src)
            {
                if (buffDic.ContainsKey(item.DeviceId))
                {
                    buffDic[item.DeviceId].Add(DataBaseDetialsModel.ToDataBaseDetialsModel(item));
                }
                else
                {
                    buffDic.Add(item.DeviceId, new List<DataBaseDetialsModel>()
                    {
                        DataBaseDetialsModel.ToDataBaseDetialsModel(item)
                    });
                }
            }

            int idx = 0;
            foreach (var item in buffDic)
            {
                idx++;

                var startTime = item.Value.Select(s => DateTime.Parse(s.CreateTime)).ToList().Min();
                var endTime = item.Value.Select(s => DateTime.Parse(s.CreateTime)).ToList().Max();

                foreach (var v in item.Value)
                {
                    v.SeqId = $"{idx.toString()} . {v.DeviceName}  [{startTime.ToString("yyyy-MM-dd HH:mm:ss")} ~ {endTime.ToString("yyyy-MM-dd HH:mm:ss")}]";


                    if (tagDic.ContainsKey(v.SeqId))
                    {
                        tagDic[v.SeqId].add(v);
                    }
                    else
                    {
                        tagDic.Add(v.SeqId, new List<DataBaseDetialsModel>()
                        {
                            v
                        });
                    }
                }
            }
            return tagDic;
        }
    }
}
