using Dapper;
using LTBLL.Utils;
using LTCore.Model;
using System;
using System.Collections.Generic;
using System.Data.Entity.Core.Metadata.Edm;
using System.Data.SQLite;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL.DataSave
{
    public class DataSaveManagerSqlite : IDataSaveManager
    {
        private string DBDir = Config.DBDir();
        public static string currentSubDBFile { get; private set; } = string.Empty;

        public DataSaveManagerSqlite()
        {
            if (!Directory.Exists(DBDir))
            {
                Directory.CreateDirectory(DBDir);
            }

            //  CreateDB();
        }


        public string CreateDB()
        {

            if (System.IO.File.Exists(currentSubDBFile))
                return currentSubDBFile;

            string dbName = $"{DateTime.Now:yyyy-MM-dd}.db";
            string fullPath = Path.Combine(DBDir, dbName);

            using var conn = new SQLiteConnection($"Data Source={fullPath}");
            conn.Open();

            conn.Execute(@"
            CREATE TABLE IF NOT EXISTS PacketData (
                Id TEXT PRIMARY KEY,
                CreateTime TEXT,
				DeviceId TEXT,
                Data BLOB,
                PortName TEXT,
                DeviceCode INTEGER,
                DeviceName TEXT,
                UnitCode INTEGER,
                UnitName TEXT,
                Material TEXT,
                Value REAL,
                ShowValue TEXT
            );");

            currentSubDBFile = fullPath;
            return dbName;
        }

        public bool SetCurrentDB(string strDBFileName)
        {
            string strDbName = DBDir + "\\" + strDBFileName;
            if (!File.Exists(strDbName))
            {
                return false;
            }
            currentSubDBFile = strDbName;
            return true;
        }
        private List<string> GetAllSubDBFiles(DateTime? dtFrom, DateTime? dtTo)
        {
            if (!Directory.Exists(DBDir))
                return new List<string>();

            if (dtFrom == null)
            {
                //如果没有设置空，就获取当前数据库
                return new List<string>() { currentSubDBFile };
            }

            var files = Directory.GetFiles(DBDir, "*.db", SearchOption.TopDirectoryOnly);
            var result = new List<string>();

            foreach (var filePath in files)
            {
                var fileName = Path.GetFileNameWithoutExtension(filePath); // "2025-05-25"
                if (!DateTime.TryParseExact(fileName, "yyyy-MM-dd", null, System.Globalization.DateTimeStyles.None, out DateTime fileDate))
                    continue; // 非法命名，跳过

                bool isInRange = true;

                if (dtFrom.HasValue && fileDate < dtFrom.Value.Date)
                    isInRange = false;

                if (dtTo.HasValue && fileDate > dtTo.Value.Date)
                    isInRange = false;

                if (isInRange)
                    result.Add(DBDir +"\\"+ Path.GetFileName(filePath)); // 只返回文件名
            }

            return result;
        }


        public bool Add(ModelNewDataParam curData)
        {

            CreateDB();


            using var conn = new SQLiteConnection($"Data Source={currentSubDBFile}");
            conn.Open();
            string sql = @"
            INSERT INTO PacketData 
            (Id, CreateTime, DeviceId,Data, PortName, DeviceCode, DeviceName, UnitCode, UnitName, Material, Value, ShowValue)
            VALUES 
            (@Id, @CreateTime, @DeviceId,@Data, @PortName, @DeviceCode, @DeviceName, @UnitCode, @UnitName, @Material, @Value, @ShowValue)";
            conn.Execute(sql, curData);
            return true;
        }


        private List<ModelNewDataParam> QueryData(
    string? dbFile = null,
    DateTime? from = null,
    DateTime? to = null,
    string? paramStr = null
             , List<string>? liDeviceId = null
            )
        {
            if (!System.IO.File.Exists(dbFile))
                return new List<ModelNewDataParam>();

            using (var conn = new SQLiteConnection($"Data Source={dbFile}"))
            {
                conn.Open();

                var sql = new StringBuilder("SELECT * FROM PacketData WHERE 1=1");
                var param = new DynamicParameters();

                if (!string.IsNullOrWhiteSpace(paramStr))
                {
                    sql.Append(" and ( PortName like %@PortName%");
                    sql.Append(" or DeviceCode like %@DeviceCode%");
                    sql.Append(" or DeviceName like %@DeviceName%");
                    sql.Append(" or UnitCode like %@UnitCode%");
                    sql.Append(" or UnitName like %@UnitName%");
                    sql.Append(" or Material like %@Material% )");

                    param.Add("PortName", param);
                    param.Add("DeviceCode", param);
                    param.Add("DeviceName", param);
                    param.Add("UnitCode", param);
                    param.Add("UnitName", param);
                    param.Add("Material", param);
                }
                if (from.HasValue)
                {
                    sql.Append(" AND CreateTime >= @From ");
                    param.Add("From", from.Value);
                }

                if (to.HasValue)
                {
                    sql.Append(" AND CreateTime <= @To ");
                    param.Add("To", to.Value);
                }

                //如果没有设置时间，则查询当前设备id的
                if(!from.HasValue && !to.HasValue && liDeviceId!=null && liDeviceId.Count > 0)
                {
                    string strIdList = string.Join("','", liDeviceId);
                    sql.Append(" AND DeviceId IN ('" + strIdList + "') ");
                }
                sql.Append(" ORDER BY CreateTime DESC ");
                return conn.Query<ModelNewDataParam>(sql.ToString(), param).ToList();
            }
        }

        public List<ModelNewDataParam> QueryDataFromMultipleDBs(
    DateTime? from = null,
     DateTime? to = null,
    string? param = null
            , List<string>? liDeviceId = null)
        {
            //CreateDB();
            if(to != null)
            {
                //如果to不为空，则往后加一天到0点
                //避免出现当天日期
                to = to.Value.Date.AddDays(1);
            }

            var result = new List<ModelNewDataParam>();

            var dbFiles = GetAllSubDBFiles(from, to);

            foreach (var dbFile in dbFiles)
            {
                var list = QueryData(
                    dbFile:dbFile,
                    from: from,
                    to: to,
                    paramStr: param,
                    liDeviceId: liDeviceId
                );

                if (list != null && list.Count > 0)
                    result.AddRange(list);
            }

            return result;
        }
    }
}
