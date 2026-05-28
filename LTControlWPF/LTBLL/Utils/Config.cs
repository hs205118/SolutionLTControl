using LTCore.Model;
using OracleInternal.Secure.Network;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.IO;
using System.Linq;
using System.Text;
using System.Windows;

namespace LTBLL.Utils
{
    public class Config
    {
        static Config()
        {

            if (!System.IO.Directory.Exists(ResourcesDir))
            {
                System.IO.Directory.CreateDirectory(ResourcesDir);
            }
            if (!System.IO.Directory.Exists(CfgDir))
            {
                System.IO.Directory.CreateDirectory(CfgDir);
            }
            if (!System.IO.Directory.Exists(LogDir))
            {
                System.IO.Directory.CreateDirectory(LogDir);
            }


            ReadConfig();
            ReadDevConfig();
        }

        public static string DBDir()
        {
            // 1. 获取用户AppData目录
            string tempDir = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            // 你也可以在这里加子目录，比如:
            string strConfigName = Environment.Is64BitProcess ? "Config64" : "Config86";
            tempDir = Path.Combine(tempDir, "LTControl", strConfigName);

            // 确保目录存在
            if (!Directory.Exists(tempDir))
            {
                Directory.CreateDirectory(tempDir);
            }

            return tempDir + "\\DB\\";
        }

        public static string LanguageDir()
        {
            var strDir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "languages");
            if (!Directory.Exists(strDir))
                Directory.CreateDirectory(strDir);
            return strDir;
        }

        public static string ResourcesDir
        {
            get
            {
                return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Resources");
            }
        }

        public static string CfgDir
        {
            get
            {
                // 1. 获取用户AppData目录
                string tempDir = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
                // 你也可以在这里加子目录，比如:
                string strConfigName = Environment.Is64BitProcess ? "Config64" : "Config86";
                tempDir = Path.Combine(tempDir, "LTControl", strConfigName);

                // 确保目录存在
                if(!Directory.Exists(tempDir))
                {
                    Directory.CreateDirectory(tempDir);
                }
                InitializeConfigFiles(tempDir);

                return tempDir;
            }
        }

        private static bool _initialized = false;

        public static void InitializeConfigFiles(string tempDir)
        {
            if (_initialized)
                return;

            _initialized = true;

            try
            {
                // 2. 读取BaseDirectory下的Config目录
                string configDir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Config");
                if (!Directory.Exists(configDir))
                {
                    //Console.WriteLine("Config目录不存在: " + configDir);
                    return;
                }

                var files = Directory.GetFiles(configDir);
                foreach (var filePath in files)
                {
                    string fileName = Path.GetFileName(filePath);
                    string destFile = Path.Combine(tempDir, fileName);

                    // 2. 判断目标目录是否已有该文件，忽略已有的
                    if (File.Exists(destFile))
                    {
                        //Console.WriteLine($"文件已存在，忽略：{fileName}");
                        continue;
                    }

                    // 拷贝文件过去
                    File.Copy(filePath, destFile);
                    //Console.WriteLine($"拷贝文件：{fileName} 到 {tempDir}");
                }
            }
            catch (Exception ex)
            {
                //Console.WriteLine("初始化配置文件时出错: " + ex.Message);
            }
        }


        #region 窗口信息

        public static string IconImage
        {
            get => System.IO.Path.Combine(ResourcesDir, "icon.png");
        }

        public static string BackImage
        {
            get => System.IO.Path.Combine(ResourcesDir, "background.jpg");
        }

        #endregion


        #region 配置数据
        public static ConfigData Cfg { get; set; } = new ConfigData();

        public static ObservableCollection<LTBLL.DevConfigModel> DevList { get; set; } = new ObservableCollection<LTBLL.DevConfigModel>();

        public static string CfgFilePath = System.IO.Path.Combine(CfgDir, "setting.xml");

        public static string DevConfigPath = System.IO.Path.Combine(CfgDir, "devconfig.json");

        public static string CoreDevConfigPath = System.IO.Path.Combine(CfgDir, "coredevlist.json");

        public static string HelpPdfFile = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "help", "readme.pdf");
        //public static string LanguageDir = System.IO.Path.Combine(CfgDir, "lang");


        public static string LogDir
        {
            get
            {
                return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "LTControl", "logs");
                //return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "log");
            }
        }

        #endregion

        #region 全局配置
        /// <summary>
        /// 创建配置文件或恢复默认设置
        /// </summary>
        public static bool CreatConfigFile()
        {
            ConfigData cd = new ConfigData();
            return Tools.WriteByXML<ConfigData>(cd, CfgFilePath);

        }
        /// <summary>
        /// 读取配置文件
        /// </summary>
        public static void ReadConfig()
        {
            try
            {
                if (!File.Exists(CfgFilePath))
                {
                    CreatConfigFile();
                }
                Cfg = Tools.ReadByXML<ConfigData>(CfgFilePath);

                // 修改时间：2026-05-28  修改原因：若配置中仍是旧生产地址则迁移为本地测试服务器地址
                if (Cfg.ServerUrl == "http://meterhelper.cn")
                {
                    Cfg.ServerUrl = "http://127.0.0.1:6688";
                    Cfg.DashboardUrl = "http://127.0.0.1:6688/api/dashboard/board";
                    ConfigAll();
                }
            }
            catch (Exception ex)
            {
                CreatConfigFile();
                Cfg = Tools.ReadByXML<ConfigData>(CfgFilePath);
            }
        }

        /// <summary>
        /// 配置全部
        /// </summary>
        public static bool ConfigAll()
        {
            try
            {
                return Tools.WriteByXML<ConfigData>(Cfg, CfgFilePath);
            }
            catch(Exception)
            {
                return false;
            }
            
        }
        #endregion

        #region 读取设备信息

        /// <summary>
        /// 创建配置文件或恢复默认设置
        /// </summary>
        /// 
        public static void CreatDevConfigFile()
        {
            if (DevList.Count <= 0)
            {
                #region 0x06
                DevList.Add(new DevConfigModel()
                {
                    DevName = "超声测厚仪",
                    DevName2 = "Ultrasonic Thickness Gauge",
                    Code = 0x06,
                    UnitLst = new ObservableCollection<UnitModel>()
                    {
                        new UnitModel(){Code = 0x11,Material = "铸钢厚度测量",Name="mm",Material2 = "Cast Iron",Name2="mm"},
                        new UnitModel(){Code = 0x12,Material = "钢厚度测量",Name="mm",Material2 = "Steel",Name2="mm"},
                        new UnitModel(){Code = 0x13,Material = "铝厚度测量",Name="mm",Material2 = "Aluminium",Name2="mm"},
                        new UnitModel(){Code = 0x14,Material = "紫铜厚度测量",Name="mm",Material2 = "Red Copper",Name2="mm"},
                        new UnitModel(){Code = 0x15,Material = "黄铜厚度测量",Name="mm",Material2 = "Brass",Name2="mm"},
                        new UnitModel(){Code = 0x16,Material = "锌厚度测量",Name="mm",Material2 = "Zinc",Name2="mm"},
                        new UnitModel(){Code = 0x17,Material = "石英厚度测量",Name="mm",Material2 = "Quartz Glass",Name2="mm"},
                        new UnitModel(){Code = 0x18,Material = "聚乙烯厚度测量",Name="mm",Material2 = "Polyethylene",Name2="mm"},
                        new UnitModel(){Code = 0x19,Material = "聚氯乙烯厚度测量",Name="mm",Material2 = "PVC",Name2="mm"},
                        new UnitModel(){Code = 0x20,Material = "灰铸铁厚度测量",Name="mm",Material2 = "Gray Cast Iron",Name2="mm"},
                        new UnitModel(){Code = 0x21,Material = "球墨铸铁厚度测量",Name="mm",Material2 = "Nodular Cast Iron",Name2="mm"},
                        new UnitModel(){Code = 0x22,Material = "厚度测量",Name="mm",Material2 = "Measured by Velocity",Name2="mm"},
                        new UnitModel(){Code = 0x23,Material = "",Name="",Material2 = "Gold",Name2="mm"},
                        new UnitModel(){Code = 0x24,Material = "",Name="",Material2 = "Silver",Name2="mm"},
                        new UnitModel(){Code = 0x25,Material = "",Name="",Material2 = "Platinum",Name2="mm"},
                        new UnitModel(){Code = 0x26,Material = "",Name="",Material2 = "Palladium",Name2="mm"},
                        new UnitModel(){Code = 0x31,Material = "铸钢厚度测量",Name="inch",Material2 = "Cast Iron",Name2="inch"},
                        new UnitModel(){Code = 0x32,Material = "钢厚度测量",Name="inch",Material2 = "Steel",Name2="inch"},
                        new UnitModel(){Code = 0x33,Material = "铝厚度测量",Name="inch",Material2 = "Aluminium",Name2="inch"},
                        new UnitModel(){Code = 0x34,Material = "紫铜厚度测量",Name="inch",Material2 = "Red Copper",Name2="inch"},
                        new UnitModel(){Code = 0x35,Material = "黄铜厚度测量",Name="inch",Material2 = "Brass",Name2="inch"},
                        new UnitModel(){Code = 0x36,Material = "锌厚度测量",Name="inch",Material2 = "Zinc",Name2="inch"},
                        new UnitModel(){Code = 0x37,Material = "石英厚度测量",Name="inch",Material2 = "Quartz Glass",Name2="inch"},
                        new UnitModel(){Code = 0x38,Material = "聚乙烯厚度测量",Name="inch",Material2 = "Polyethylene",Name2="inch"},
                        new UnitModel(){Code = 0x39,Material = "聚氯乙烯厚度测量",Name="inch",Material2 = "PVC",Name2="inch"},
                        new UnitModel(){Code = 0x40,Material = "灰铸铁厚度测量",Name="inch",Material2 = "Gray Cast Iron",Name2="inch"},
                        new UnitModel(){Code = 0x41,Material = "球墨铸铁厚度测量",Name="inch",Material2 = "Nodular Cast Iron",Name2="inch"},
                        new UnitModel(){Code = 0x42,Material = "厚度测量",Name="inch",Material2 = "Measured by Velocity",Name2="inch"},
                        new UnitModel(){Code = 0x43,Material = "",Name="",Material2 = "Gold",Name2="inch"},
                        new UnitModel(){Code = 0x44,Material = "",Name="",Material2 = "Siver",Name2="inch"},
                        new UnitModel(){Code = 0x45,Material = "",Name="",Material2 = "Platinum",Name2="inch"},
                        new UnitModel(){Code = 0x46,Material = "",Name="",Material2 = "Palladium",Name2="inch"},
                    }
                });
                #endregion

                #region 0x03
                DevList.Add(new DevConfigModel()
                {
                    DevName = "水分仪",
                    DevName2 = "Moisture Meter",
                    Code = 0x03,
                    UnitLst = new ObservableCollection<UnitModel>()
                    {
                        new UnitModel(){Code = 0x10,Material = "针式, 代码 cd00",Name="%WME",Material2 = "Pin type, Code=00",Name2="%"},
                        new UnitModel(){Code = 0x11,Material = "针式, 代码 cd01",Name="%WME",Material2 = "Pin type, Code=01",Name2="%"},
                        new UnitModel(){Code = 0x12,Material = "针式, 代码 cd02",Name="%WME",Material2 = "Pin type, Code=02",Name2="%"},
                        new UnitModel(){Code = 0x13,Material = "针式, 代码 cd03",Name="%WME",Material2 = "Pin type, Code=03",Name2="%"},
                        new UnitModel(){Code = 0x14,Material = "针式, 代码 cd04",Name="%WME",Material2 = "Pin type, Code=04",Name2="%"},
                        new UnitModel(){Code = 0x15,Material = "针式, 代码 cd05",Name="%WME",Material2 = "Pin type, Code=05",Name2="%"},
                        new UnitModel(){Code = 0x16,Material = "针式, 代码 cd06",Name="%WME",Material2 = "Pin type, Code=06",Name2="%"},
                        new UnitModel(){Code = 0x17,Material = "针式, 代码 cd07",Name="%WME",Material2 = "Pin type, Code=07",Name2="%"},
                        new UnitModel(){Code = 0x18,Material = "针式, 代码 cd08",Name="%WME",Material2 = "Pin type, Code=08",Name2="%"},
                        new UnitModel(){Code = 0x19,Material = "针式, 代码 cd09",Name="%WME",Material2 = "Pin type, Code=09",Name2="%"},
                        new UnitModel(){Code = 0x20,Material = "感应式, 代码 cd00",Name="%",Material2 = "Search type, Code=00",Name2="%"},
                        new UnitModel(){Code = 0x21,Material = "感应式, 代码 cd01",Name="%",Material2 = "Search type, Code=01",Name2="%"},
                        new UnitModel(){Code = 0x22,Material = "感应式, 代码 cd02",Name="%",Material2 = "Search type, Code=02",Name2="%"},
                        new UnitModel(){Code = 0x23,Material = "感应式, 代码 cd03",Name="%",Material2 = "Search type, Code=03",Name2="%"},
                        new UnitModel(){Code = 0x24,Material = "感应式, 代码 cd04",Name="%",Material2 = "Search type, Code=04",Name2="%"},
                        new UnitModel(){Code = 0x25,Material = "感应式, 代码 cd05",Name="%",Material2 = "Search type, Code=05",Name2="%"},
                        new UnitModel(){Code = 0x26,Material = "感应式, 代码 cd06",Name="%",Material2 = "Search type, Code=06",Name2="%"},
                        new UnitModel(){Code = 0x27,Material = "感应式, 代码 cd07",Name="%",Material2 = "Search type, Code=07",Name2="%"},
                        new UnitModel(){Code = 0x28,Material = "感应式, 代码 cd08",Name="%",Material2 = "Search type, Code=08",Name2="%"},
                        new UnitModel(){Code = 0x29,Material = "感应式, 代码 cd09",Name="%",Material2 = "Search type, Code=09",Name2="%"},
                        new UnitModel(){Code = 0x30,Material = "感应式, 代码 cd10",Name="%",Material2 = "Search type, Code=10",Name2="%"},
                        new UnitModel(){Code = 0x31,Material = "感应式, 代码 cd11",Name="%",Material2 = "Search type, Code=11",Name2="%"},
                        new UnitModel(){Code = 0x32,Material = "感应式, 代码 cd12",Name="%",Material2 = "Search type, Code=12",Name2="%"},
                        new UnitModel(){Code = 0x33,Material = "感应式, 代码 cd13",Name="%",Material2 = "Search type, Code=13",Name2="%"},
                        new UnitModel(){Code = 0x34,Material = "感应式, 代码 cd14",Name="%",Material2 = "Search type, Code=14",Name2="%"},
                        new UnitModel(){Code = 0x35,Material = "感应式, 代码 cd15",Name="%",Material2 = "Search type, Code=15",Name2="%"},
                        new UnitModel(){Code = 0x36,Material = "感应式, 代码 cd16",Name="%",Material2 = "Search type, Code=16",Name2="%"},
                        new UnitModel(){Code = 0x37,Material = "感应式, 代码 cd17",Name="%",Material2 = "Search type, Code=17",Name2="%"},
                        new UnitModel(){Code = 0x38,Material = "感应式, 代码 cd18",Name="%",Material2 = "Search type, Code=18",Name2="%"},
                        new UnitModel(){Code = 0x39,Material = "感应式, 代码 cd19",Name="%",Material2 = "Search type, Code=19",Name2="%"},
                        new UnitModel(){Code = 0x40,Material = "感应式, 代码 cd20",Name="%",Material2 = "Search type, Code=20",Name2="%"},

                    }
                });
                #endregion

                #region 0x30
                DevList.Add(new DevConfigModel()
                {
                    DevName = "粮食水分仪",
                    Code = 0x30,
                    UnitLst = new ObservableCollection<UnitModel>()
                    {
                        new UnitModel() { Code = 0x00, Material = "代码=00, 木质纤维类", Name = "%" },
                        new UnitModel() { Code = 0x01, Material = "代码=01, 小麦/黑麦(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x02, Material = "代码=02, 小麦/黑麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x03, Material = "代码=03, 稻谷(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x04, Material = "代码=04, 稻谷(粉)", Name = "%" },
                        new UnitModel() { Code = 0x05, Material = "代码=05, 大米(碾过的)", Name = "%" },
                        new UnitModel() { Code = 0x06, Material = "代码=06, 粗粒小麦粉 [7semE5li:nE] n.粗粒小麦粉", Name = "%" },
                        new UnitModel() { Code = 0x07, Material = "代码=07, 玉米(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x08, Material = "代码=08, 玉米(粉)", Name = "%" },
                        new UnitModel() { Code = 0x09, Material = "代码=09, 大豆(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x10, Material = "代码=10, 大豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x11, Material = "代码=11, 大麦/燕麦(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x12, Material = "代码=12, 大麦/燕麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x13, Material = "代码=13, 咖啡(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x14, Material = "代码=14, 咖啡(粉)", Name = "%" },
                        new UnitModel() { Code = 0x15, Material = "代码=15, 嫩咖啡豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x16, Material = "代码=16, 可可豆(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x17, Material = "代码=17, 亚麻籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x18, Material = "代码=18, 扁豆(粉/ 整粒)", Name = "%" },
                        new UnitModel() { Code = 0x19, Material = "代码=19, 油籽渣(粉)", Name = "%" },
                        new UnitModel() { Code = 0x20, Material = "代码=20, 芥子(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x21, Material = "代码=21, 高粱/蜀黍（整粒)", Name = "%" },
                        new UnitModel() { Code = 0x22, Material = "代码=22, 高粱/蜀黍(粉)", Name = "%" },
                        new UnitModel() { Code = 0x23, Material = "代码=23, 葵花籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x24, Material = "代码=24, 甜菜籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x25, Material = "代码=25, 亚麻布", Name = "%" },
                        new UnitModel() { Code = 0x26, Material = "代码=26, 豌豆 (Progreta)(粉)", Name = "%" },
                        new UnitModel() { Code = 0x27, Material = "代码=27, 豌豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x28, Material = "代码=28, 带壳花生(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x29, Material = "代码=29, 草籽/黑麦草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x30, Material = "代码=30, 草籽/鸭茅草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x31, Material = "代码=31, 面粉/软麦", Name = "%" },
                        new UnitModel() { Code = 0x32, Material = "代码=32, 三叶草/白籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x33, Material = "代码=33, 三叶草/苜蓿草 [lu:5sE:n] n.[植]紫花苜蓿 lucerne [英汉进出口商品词汇大全] 苜蓿草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x34, Material = "代码=34, 荞麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x35, Material = "代码=35, 芸苔/球芽甘蓝,卷心菜籽", Name = "%" },
                        new UnitModel() { Code = 0x36, Material = "代码=36, 豆类/冬季饲料(粉)", Name = "%" },
                    }
                });
                #endregion

                #region 多做几组测试数据
                {
                    #region 0x31
                    DevList.Add(new DevConfigModel()
                    {
                        DevName = "测试1",
                        DevName2 = "Test1",
                        Code = 0x31,
                        UnitLst = new ObservableCollection<UnitModel>()
                    {
                        new UnitModel(){Code = 0x10,Material = "针式, 代码 cd00",Name="%WME",Material2 = "Pin type, Code=00",Name2="%"},
                        new UnitModel(){Code = 0x11,Material = "针式, 代码 cd01",Name="%WME",Material2 = "Pin type, Code=01",Name2="%"},
                        new UnitModel(){Code = 0x12,Material = "针式, 代码 cd02",Name="%WME",Material2 = "Pin type, Code=02",Name2="%"},
                        new UnitModel(){Code = 0x13,Material = "针式, 代码 cd03",Name="%WME",Material2 = "Pin type, Code=03",Name2="%"},
                        new UnitModel(){Code = 0x14,Material = "针式, 代码 cd04",Name="%WME",Material2 = "Pin type, Code=04",Name2="%"},
                        new UnitModel(){Code = 0x15,Material = "针式, 代码 cd05",Name="%WME",Material2 = "Pin type, Code=05",Name2="%"},
                        new UnitModel(){Code = 0x16,Material = "针式, 代码 cd06",Name="%WME",Material2 = "Pin type, Code=06",Name2="%"},
                        new UnitModel(){Code = 0x17,Material = "针式, 代码 cd07",Name="%WME",Material2 = "Pin type, Code=07",Name2="%"},
                        new UnitModel(){Code = 0x18,Material = "针式, 代码 cd08",Name="%WME",Material2 = "Pin type, Code=08",Name2="%"},
                        new UnitModel(){Code = 0x19,Material = "针式, 代码 cd09",Name="%WME",Material2 = "Pin type, Code=09",Name2="%"},
                        new UnitModel(){Code = 0x20,Material = "感应式, 代码 cd00",Name="%",Material2 = "Search type, Code=00",Name2="%"},
                        new UnitModel(){Code = 0x21,Material = "感应式, 代码 cd01",Name="%",Material2 = "Search type, Code=01",Name2="%"},
                        new UnitModel(){Code = 0x22,Material = "感应式, 代码 cd02",Name="%",Material2 = "Search type, Code=02",Name2="%"},
                        new UnitModel(){Code = 0x23,Material = "感应式, 代码 cd03",Name="%",Material2 = "Search type, Code=03",Name2="%"},
                        new UnitModel(){Code = 0x24,Material = "感应式, 代码 cd04",Name="%",Material2 = "Search type, Code=04",Name2="%"},
                        new UnitModel(){Code = 0x25,Material = "感应式, 代码 cd05",Name="%",Material2 = "Search type, Code=05",Name2="%"},
                        new UnitModel(){Code = 0x26,Material = "感应式, 代码 cd06",Name="%",Material2 = "Search type, Code=06",Name2="%"},
                        new UnitModel(){Code = 0x27,Material = "感应式, 代码 cd07",Name="%",Material2 = "Search type, Code=07",Name2="%"},
                        new UnitModel(){Code = 0x28,Material = "感应式, 代码 cd08",Name="%",Material2 = "Search type, Code=08",Name2="%"},
                        new UnitModel(){Code = 0x29,Material = "感应式, 代码 cd09",Name="%",Material2 = "Search type, Code=09",Name2="%"},
                        new UnitModel(){Code = 0x30,Material = "感应式, 代码 cd10",Name="%",Material2 = "Search type, Code=10",Name2="%"},
                        new UnitModel(){Code = 0x31,Material = "感应式, 代码 cd11",Name="%",Material2 = "Search type, Code=11",Name2="%"},
                        new UnitModel(){Code = 0x32,Material = "感应式, 代码 cd12",Name="%",Material2 = "Search type, Code=12",Name2="%"},
                        new UnitModel(){Code = 0x33,Material = "感应式, 代码 cd13",Name="%",Material2 = "Search type, Code=13",Name2="%"},
                        new UnitModel(){Code = 0x34,Material = "感应式, 代码 cd14",Name="%",Material2 = "Search type, Code=14",Name2="%"},
                        new UnitModel(){Code = 0x35,Material = "感应式, 代码 cd15",Name="%",Material2 = "Search type, Code=15",Name2="%"},
                        new UnitModel(){Code = 0x36,Material = "感应式, 代码 cd16",Name="%",Material2 = "Search type, Code=16",Name2="%"},
                        new UnitModel(){Code = 0x37,Material = "感应式, 代码 cd17",Name="%",Material2 = "Search type, Code=17",Name2="%"},
                        new UnitModel(){Code = 0x38,Material = "感应式, 代码 cd18",Name="%",Material2 = "Search type, Code=18",Name2="%"},
                        new UnitModel(){Code = 0x39,Material = "感应式, 代码 cd19",Name="%",Material2 = "Search type, Code=19",Name2="%"},
                        new UnitModel(){Code = 0x40,Material = "感应式, 代码 cd20",Name="%",Material2 = "Search type, Code=20",Name2="%"},

                    }
                    });
                    #endregion

                    #region 0x32
                    DevList.Add(new DevConfigModel()
                    {
                        DevName = "测试2",
                        DevName2 = "Test2",
                        Code = 0x32,
                        UnitLst = new ObservableCollection<UnitModel>()
                    {
                        new UnitModel(){Code = 0x10,Material = "针式, 代码 cd00",Name="%WME",Material2 = "Pin type, Code=00",Name2="%"},
                        new UnitModel(){Code = 0x11,Material = "针式, 代码 cd01",Name="%WME",Material2 = "Pin type, Code=01",Name2="%"},
                        new UnitModel(){Code = 0x12,Material = "针式, 代码 cd02",Name="%WME",Material2 = "Pin type, Code=02",Name2="%"},
                        new UnitModel(){Code = 0x13,Material = "针式, 代码 cd03",Name="%WME",Material2 = "Pin type, Code=03",Name2="%"},
                        new UnitModel(){Code = 0x14,Material = "针式, 代码 cd04",Name="%WME",Material2 = "Pin type, Code=04",Name2="%"},
                        new UnitModel(){Code = 0x15,Material = "针式, 代码 cd05",Name="%WME",Material2 = "Pin type, Code=05",Name2="%"},
                        new UnitModel(){Code = 0x16,Material = "针式, 代码 cd06",Name="%WME",Material2 = "Pin type, Code=06",Name2="%"},
                        new UnitModel(){Code = 0x17,Material = "针式, 代码 cd07",Name="%WME",Material2 = "Pin type, Code=07",Name2="%"},
                        new UnitModel(){Code = 0x18,Material = "针式, 代码 cd08",Name="%WME",Material2 = "Pin type, Code=08",Name2="%"},
                        new UnitModel(){Code = 0x19,Material = "针式, 代码 cd09",Name="%WME",Material2 = "Pin type, Code=09",Name2="%"},
                        new UnitModel(){Code = 0x20,Material = "感应式, 代码 cd00",Name="%",Material2 = "Search type, Code=00",Name2="%"},
                        new UnitModel(){Code = 0x21,Material = "感应式, 代码 cd01",Name="%",Material2 = "Search type, Code=01",Name2="%"},
                        new UnitModel(){Code = 0x22,Material = "感应式, 代码 cd02",Name="%",Material2 = "Search type, Code=02",Name2="%"},
                        new UnitModel(){Code = 0x23,Material = "感应式, 代码 cd03",Name="%",Material2 = "Search type, Code=03",Name2="%"},
                        new UnitModel(){Code = 0x24,Material = "感应式, 代码 cd04",Name="%",Material2 = "Search type, Code=04",Name2="%"},
                        new UnitModel(){Code = 0x25,Material = "感应式, 代码 cd05",Name="%",Material2 = "Search type, Code=05",Name2="%"},
                        new UnitModel(){Code = 0x26,Material = "感应式, 代码 cd06",Name="%",Material2 = "Search type, Code=06",Name2="%"},
                        new UnitModel(){Code = 0x27,Material = "感应式, 代码 cd07",Name="%",Material2 = "Search type, Code=07",Name2="%"},
                        new UnitModel(){Code = 0x28,Material = "感应式, 代码 cd08",Name="%",Material2 = "Search type, Code=08",Name2="%"},
                        new UnitModel(){Code = 0x29,Material = "感应式, 代码 cd09",Name="%",Material2 = "Search type, Code=09",Name2="%"},
                        new UnitModel(){Code = 0x30,Material = "感应式, 代码 cd10",Name="%",Material2 = "Search type, Code=10",Name2="%"},
                        new UnitModel(){Code = 0x31,Material = "感应式, 代码 cd11",Name="%",Material2 = "Search type, Code=11",Name2="%"},
                        new UnitModel(){Code = 0x32,Material = "感应式, 代码 cd12",Name="%",Material2 = "Search type, Code=12",Name2="%"},
                        new UnitModel(){Code = 0x33,Material = "感应式, 代码 cd13",Name="%",Material2 = "Search type, Code=13",Name2="%"},
                        new UnitModel(){Code = 0x34,Material = "感应式, 代码 cd14",Name="%",Material2 = "Search type, Code=14",Name2="%"},
                        new UnitModel(){Code = 0x35,Material = "感应式, 代码 cd15",Name="%",Material2 = "Search type, Code=15",Name2="%"},
                        new UnitModel(){Code = 0x36,Material = "感应式, 代码 cd16",Name="%",Material2 = "Search type, Code=16",Name2="%"},
                        new UnitModel(){Code = 0x37,Material = "感应式, 代码 cd17",Name="%",Material2 = "Search type, Code=17",Name2="%"},
                        new UnitModel(){Code = 0x38,Material = "感应式, 代码 cd18",Name="%",Material2 = "Search type, Code=18",Name2="%"},
                        new UnitModel(){Code = 0x39,Material = "感应式, 代码 cd19",Name="%",Material2 = "Search type, Code=19",Name2="%"},
                        new UnitModel(){Code = 0x40,Material = "感应式, 代码 cd20",Name="%",Material2 = "Search type, Code=20",Name2="%"},

                    }
                    });
                    #endregion

                    #region 0x33
                    DevList.Add(new DevConfigModel()
                    {
                        DevName = "测试3",
                        Code = 0x33,
                        UnitLst = new ObservableCollection<UnitModel>()
                    {
                        new UnitModel() { Code = 0x00, Material = "代码=00, 木质纤维类", Name = "%" },
                        new UnitModel() { Code = 0x01, Material = "代码=01, 小麦/黑麦(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x02, Material = "代码=02, 小麦/黑麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x03, Material = "代码=03, 稻谷(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x04, Material = "代码=04, 稻谷(粉)", Name = "%" },
                        new UnitModel() { Code = 0x05, Material = "代码=05, 大米(碾过的)", Name = "%" },
                        new UnitModel() { Code = 0x06, Material = "代码=06, 粗粒小麦粉 [7semE5li:nE] n.粗粒小麦粉", Name = "%" },
                        new UnitModel() { Code = 0x07, Material = "代码=07, 玉米(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x08, Material = "代码=08, 玉米(粉)", Name = "%" },
                        new UnitModel() { Code = 0x09, Material = "代码=09, 大豆(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x10, Material = "代码=10, 大豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x11, Material = "代码=11, 大麦/燕麦(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x12, Material = "代码=12, 大麦/燕麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x13, Material = "代码=13, 咖啡(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x14, Material = "代码=14, 咖啡(粉)", Name = "%" },
                        new UnitModel() { Code = 0x15, Material = "代码=15, 嫩咖啡豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x16, Material = "代码=16, 可可豆(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x17, Material = "代码=17, 亚麻籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x18, Material = "代码=18, 扁豆(粉/ 整粒)", Name = "%" },
                        new UnitModel() { Code = 0x19, Material = "代码=19, 油籽渣(粉)", Name = "%" },
                        new UnitModel() { Code = 0x20, Material = "代码=20, 芥子(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x21, Material = "代码=21, 高粱/蜀黍（整粒)", Name = "%" },
                        new UnitModel() { Code = 0x22, Material = "代码=22, 高粱/蜀黍(粉)", Name = "%" },
                        new UnitModel() { Code = 0x23, Material = "代码=23, 葵花籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x24, Material = "代码=24, 甜菜籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x25, Material = "代码=25, 亚麻布", Name = "%" },
                        new UnitModel() { Code = 0x26, Material = "代码=26, 豌豆 (Progreta)(粉)", Name = "%" },
                        new UnitModel() { Code = 0x27, Material = "代码=27, 豌豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x28, Material = "代码=28, 带壳花生(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x29, Material = "代码=29, 草籽/黑麦草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x30, Material = "代码=30, 草籽/鸭茅草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x31, Material = "代码=31, 面粉/软麦", Name = "%" },
                        new UnitModel() { Code = 0x32, Material = "代码=32, 三叶草/白籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x33, Material = "代码=33, 三叶草/苜蓿草 [lu:5sE:n] n.[植]紫花苜蓿 lucerne [英汉进出口商品词汇大全] 苜蓿草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x34, Material = "代码=34, 荞麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x35, Material = "代码=35, 芸苔/球芽甘蓝,卷心菜籽", Name = "%" },
                        new UnitModel() { Code = 0x36, Material = "代码=36, 豆类/冬季饲料(粉)", Name = "%" },
                    }
                    });
                    #endregion

                    #region 0x34
                    DevList.Add(new DevConfigModel()
                    {
                        DevName = "测试4",
                        Code = 0x34,
                        UnitLst = new ObservableCollection<UnitModel>()
                    {
                        new UnitModel() { Code = 0x00, Material = "代码=00, 木质纤维类", Name = "%" },
                        new UnitModel() { Code = 0x01, Material = "代码=01, 小麦/黑麦(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x02, Material = "代码=02, 小麦/黑麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x03, Material = "代码=03, 稻谷(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x04, Material = "代码=04, 稻谷(粉)", Name = "%" },
                        new UnitModel() { Code = 0x05, Material = "代码=05, 大米(碾过的)", Name = "%" },
                        new UnitModel() { Code = 0x06, Material = "代码=06, 粗粒小麦粉 [7semE5li:nE] n.粗粒小麦粉", Name = "%" },
                        new UnitModel() { Code = 0x07, Material = "代码=07, 玉米(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x08, Material = "代码=08, 玉米(粉)", Name = "%" },
                        new UnitModel() { Code = 0x09, Material = "代码=09, 大豆(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x10, Material = "代码=10, 大豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x11, Material = "代码=11, 大麦/燕麦(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x12, Material = "代码=12, 大麦/燕麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x13, Material = "代码=13, 咖啡(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x14, Material = "代码=14, 咖啡(粉)", Name = "%" },
                        new UnitModel() { Code = 0x15, Material = "代码=15, 嫩咖啡豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x16, Material = "代码=16, 可可豆(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x17, Material = "代码=17, 亚麻籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x18, Material = "代码=18, 扁豆(粉/ 整粒)", Name = "%" },
                        new UnitModel() { Code = 0x19, Material = "代码=19, 油籽渣(粉)", Name = "%" },
                        new UnitModel() { Code = 0x20, Material = "代码=20, 芥子(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x21, Material = "代码=21, 高粱/蜀黍（整粒)", Name = "%" },
                        new UnitModel() { Code = 0x22, Material = "代码=22, 高粱/蜀黍(粉)", Name = "%" },
                        new UnitModel() { Code = 0x23, Material = "代码=23, 葵花籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x24, Material = "代码=24, 甜菜籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x25, Material = "代码=25, 亚麻布", Name = "%" },
                        new UnitModel() { Code = 0x26, Material = "代码=26, 豌豆 (Progreta)(粉)", Name = "%" },
                        new UnitModel() { Code = 0x27, Material = "代码=27, 豌豆(粉)", Name = "%" },
                        new UnitModel() { Code = 0x28, Material = "代码=28, 带壳花生(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x29, Material = "代码=29, 草籽/黑麦草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x30, Material = "代码=30, 草籽/鸭茅草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x31, Material = "代码=31, 面粉/软麦", Name = "%" },
                        new UnitModel() { Code = 0x32, Material = "代码=32, 三叶草/白籽(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x33, Material = "代码=33, 三叶草/苜蓿草 [lu:5sE:n] n.[植]紫花苜蓿 lucerne [英汉进出口商品词汇大全] 苜蓿草(整粒)", Name = "%" },
                        new UnitModel() { Code = 0x34, Material = "代码=34, 荞麦(粉)", Name = "%" },
                        new UnitModel() { Code = 0x35, Material = "代码=35, 芸苔/球芽甘蓝,卷心菜籽", Name = "%" },
                        new UnitModel() { Code = 0x36, Material = "代码=36, 豆类/冬季饲料(粉)", Name = "%" },
                    }
                    });
                    #endregion
                }
                #endregion
            }
            //Tools.WriteByJson<ObservableCollection<LTBLL.DevConfigModel>>(DevList, DevConfigPath);

            WriteDevConfig();

        }
        /// <summary>
        /// 读取配置文件
        /// </summary>
        public static void ReadDevConfig()
        {
            try
            {
                if (!File.Exists(DevConfigPath))
                {
                    CreatDevConfigFile();
                }
                DevList = Tools.ReadByJson<ObservableCollection<LTBLL.DevConfigModel>>(DevConfigPath);

            }
            catch (Exception ex)
            {
                CreatDevConfigFile();
                DevList = Tools.ReadByJson<ObservableCollection<LTBLL.DevConfigModel>>(DevConfigPath);
            }
        }

        /// <summary>
        /// 配置全部
        /// </summary>
        public static bool WriteDevConfig()
        {
            if(!Tools.WriteByJson<ObservableCollection<LTBLL.DevConfigModel>>(DevList, DevConfigPath))
            {
                return false;
            }

            ModelStartParam m = new ModelStartParam() 
            {
                OnePacketTimeSecond = Config.Cfg.OnePacketTimeHour * 3600 + Config.Cfg.OnePacketTimeminute * 60 + Config.Cfg.OnePacketTimeSecond,
                DeviceConfg = BLLDevModelToCoreDevModel()
            };
            if(!Tools.WriteByJson<ModelStartParam>(m, CoreDevConfigPath))
            {
                return false;
            }
            return true;
        }

        public static ModelDeviceConfig BLLDevModelToCoreDevModel()
        {
            return new ModelDeviceConfig()
            {
                ListDevices = Config.DevList.Select(s => s.ToCoreDevModel()).ToList(),
                BaudrateArry = Config.Cfg.BaudrateArry.Split(';', StringSplitOptions.RemoveEmptyEntries).Select(s => int.Parse(s)).ToList()
            };
        }

        #endregion


    }
}
