using LTCore.Model;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL.DataSave
{
    /// <summary>
    /// 这是一个接口类
    /// 实现了如下功能
    /// 1. 创建一个主sqlite数据库 MainDB，去存储所有的子数据库文件
    /// 2. 每次调用CreateDB去创建一个新的数据库文件Sub20250517094710.db，并在 MainDB 中添加一行记录，对应的实体是EntityDBRecord
    /// 3. 调用Add去“Sub20250517094710.db”中添加一条记录，对应的实体类是 ModelNewDataParam
    /// 4. 传入 ModelNewDataParam 这个对象的过滤参数，去查询当前数据库中满足条件的数据
    /// </summary>
    public interface IDataSaveManager
    {
        /// <summary>
        /// 根据年月日时间分秒，创建一个数据库对象，在当前类中管理
        /// </summary>
        /// <returns></returns>
        public string CreateDB();

        public bool SetCurrentDB(string strDBFileName);



        /// <summary>
        /// 对当前正在操作的数据库添加一条数据记录
        /// </summary>
        /// <param name="curData"></param>
        /// <returns></returns>
        public bool Add(ModelNewDataParam curData);

    }
}
