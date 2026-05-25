using LTCore.Model;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL.DataSave
{
    public class DataSaveManagerTest
    {
        public void DoTest()
        {
            IDataSaveManager manager = new DataSaveManagerSqlite();

            Console.WriteLine("=== 测试开始 ===");

            #region 创建第一个数据库
            string strFirstDBName = manager.CreateDB(); 

            {
                for (int i = 0; i < 5; i++)
                {
                    var data = new ModelNewDataParam
                    {
                        PortName = "COM3",
                        DeviceCode = 0x32,
                        DeviceName = "推拉力计",
                        UnitCode = 0x31,
                        UnitName = "Kgf",
                        Material = i % 2 == 0 ? "钢" : "铝",
                        Value = 2.45 + i,
                        ShowValue = $"{2.45 + i} Kgf",
                        Data = new byte[] { 0x10, 0x08, 0x32, 0x31, 0x0A, 0x0A, 0x02, 0x04, 0x05, 0x02, 0x6C }
                    };

                    manager.Add(data);
                }
                //var vData = manager.QueryData(
                //    deviceCode: 0x32,
                //    material: "钢"
                //    );
            }
            #endregion

            #region 创建第二个数据库
            manager.CreateDB();

            {
                for (int i = 0; i < 5; i++)
                {
                    var data = new ModelNewDataParam
                    {
                        PortName = "COM3",
                        DeviceCode = 0x32,
                        DeviceName = "推拉力计",
                        UnitCode = 0x31,
                        UnitName = "Kgf",
                        Material = i % 2 == 0 ? "黄金" : "白银",
                        Value = 2.45 + i,
                        ShowValue = $"{2.45 + i} Kgf",
                        Data = new byte[] { 0x10, 0x08, 0x32, 0x31, 0x0A, 0x0A, 0x02, 0x04, 0x05, 0x02, 0x6C }
                    };

                    manager.Add(data);
                }
                //var vData = manager.QueryData(
                //    deviceCode: 0x32,
                //    material: "黄金"
                //    );
            }
            #endregion

            #region 切换到第一个DB
            {
                manager.SetCurrentDB(strFirstDBName);
                //var vData = manager.QueryData(
                //    deviceCode: 0x32,
                //    material: "钢"
                //    );
            }
            #endregion

            #region 获取主库中所有的子数据库
            {
              //  var dbRecords = manager.GetAllDBFileName(DateTime.MinValue, DateTime.MaxValue);
            }
            #endregion

            #region 获取当前数据库文件中存在的数据库文件
            {
               // var allSubDbFiles = manager.GetAllSubDBFiles();
            }
            #endregion

            #region 查询多个数据库文件
            {
                //var allSubDbFiles = manager.GetAllSubDBFiles();
                //var queryResult = manager.QueryDataFromMultipleDBs(
                //dbFiles: allSubDbFiles,
                //deviceCode: 0x32,
                //from: DateTime.Today.AddDays(-1),
                //to: DateTime.Today.AddDays(1)
                //);
            }
            #endregion
            
            Console.WriteLine("=== 测试结束 ===");
        }
    }
}
