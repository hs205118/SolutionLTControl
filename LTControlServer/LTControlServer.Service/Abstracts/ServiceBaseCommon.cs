using AutoMapper;
using EntityFramework.Extensions;
using Mehdime.Entity;
using LTControlServer.Core.Extentions;
using LTControlServer.Entity;
using LTControlServer.Entity.Base;
using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.Data;
using System.Data.Entity;
using System.Data.Entity.Migrations;
using System.Linq;
using System.Linq.Dynamic;
using System.Linq.Expressions;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Abstracts
{
    public class ServiceBaseCommon<T1,T2>
        : ServiceBase<T1>,IServiceBaseCommon<T2>
        where T1:BaseEntity
        where T2:class
    {
        #region 构造函数注册上下文
        public IDbContextScopeFactory _dbScopeFactory { get; set; }
        #endregion

        

        /// <summary>
		/// 添加
		/// </summary>
		/// <param name="dto">实体</param>
		/// <returns></returns>
		public bool Add(T2 dto)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var entity = Mapper.Map<T2, T1>(dto);
                dbSet.Add(entity);
                var count = db.SaveChanges();
                return count > 0;
            }
        }

        

        #region 事务的方式执行
        public bool RunTransaction(Action<DbContext> dbActions)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                using (var transaction = db.Database.BeginTransaction())
                {
                    try
                    {
                        dbActions(db);

                        db.SaveChanges();
                        transaction.Commit();
                        return true;
                    }
                    catch
                    {
                        transaction.Rollback();
                        return false;
                    }
                }
            }
        }

        public TEntity MapperMap<TDto, TEntity>(TDto tDto)
        {
            return Mapper.Map<TDto, TEntity>(tDto);
        }
        #endregion

        public T2 Add2(T2 dto)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var entity = Mapper.Map<T2, T1>(dto);
                var vRet = dbSet.Add(entity);
                var count = db.SaveChanges();
                if(count <= 0)
                {
                    return null;
                }
                var vNew = Mapper.Map<T1,T2>(vRet);

                return vNew;
            }
        }

        /// <summary>
        /// 批量添加
        /// </summary>
        /// <param name="dtos">集合</param>
        /// <returns></returns>
        public bool Add(List<T2> dtos)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var entities = Mapper.Map<List<T2>, List<T1>>(dtos);
                dbSet.AddRange(entities);
                return db.SaveChanges() > 0;
            }
        }

        /// <summary>
        /// 编辑
        /// </summary>
        /// <param name="dto">实体</param>
        /// <returns></returns>
        public bool Update(T2 dto)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                //db.Database.Log = s =>
                //{
                //    System.Diagnostics.Debug.WriteLine(s);
                //};
                var dbSet = GetDbSet(db);
                var entity = Mapper.Map<T2, T1>(dto);
                dbSet.Attach(entity);
                db.Entry(entity).State = EntityState.Modified;
                return db.SaveChanges() > 0;
            }
        }

        /// <summary>
        /// 批量更新
        /// </summary>
        /// <param name="dtos">实体集合</param>
        /// <returns></returns>
        public bool Update(IEnumerable<T2> dtos)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var entities = Mapper.Map<IEnumerable<T2>, IEnumerable<T1>>(dtos);
                dbSet.AddOrUpdate(entities.ToArray());
                return db.SaveChanges() > 0;
            }
        }
        

        /// <summary>
        /// 批量删除
        /// </summary>
        /// <param name="exp">条件表达式</param>
        /// <returns></returns>
        public bool Delete(Expression<Func<T2, bool>> exp)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var where = exp.Cast<T2, T1, bool>();

                var models = dbSet.Where(where);
                dbSet.RemoveRange(models);
                return db.SaveChanges() > 0;
            }
        }

        /// <summary>
        /// 采用标记的方式执行删除操作
        /// </summary>
        /// <param name="exp"></param>
        /// <returns></returns>
        public bool DeleteBySetTag(Expression<Func<T2, bool>> exp)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var where = exp.Cast<T2, T1, bool>();
                var models = dbSet.Where(where);
                foreach (var model in models)
                {
                    model.IsDeleted = true;
                }
                dbSet.AddOrUpdate(models.ToArray());
                return db.SaveChanges() > 0;
            }
        }
        /// <summary>
		/// 删除emailreceiver
		/// </summary>
		/// <param name="id">Id</param>
		/// <returns></returns>
		public bool Delete(int id)
        {
            using (var scope = _dbScopeFactory.Create())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);

                var model = dbSet.FirstOrDefault(item => item.Id == id);
                dbSet.Remove(model);
                return db.SaveChanges() > 0;
            }
        }


        /// <summary>
        /// 分页获取Cate
        /// </summary>
        /// <param name="queryBase">QueryBase</param>
		/// <param name="exp">过滤条件</param>
		/// <param name="orderExp">排序条件</param>
		/// <param name="isDesc">是否是降序排列</param>
        /// <returns></returns>
        public ResultDto<T2> GetWithPages<OrderKeyType>(QueryBase queryBase, Expression<Func<T2, bool>> exp, Expression<Func<T2, OrderKeyType>> orderExp, bool isDesc = true)
        {
            using (var scope = _dbScopeFactory.CreateReadOnly())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var where = exp.Cast<T2, T1, bool>();
                var order = orderExp.Cast<T2, T1, OrderKeyType>();
                var query = GetQuery(dbSet, where, order, isDesc);

                var query_count = query.FutureCount();
                var query_list = query.Skip(queryBase.Start).Take(queryBase.Length).Future();
                var list = query_list.ToList();

                var dto = new ResultDto<T2>
                {
                    recordsTotal = query_count.Value,
                    data = Mapper.Map<List<T1>, List<T2>>(list)
                };
                return dto;
            }
        }

        /// <summary>
        /// 分页获取Cate
        /// </summary>
        /// <param name="queryBase">QueryBase</param>
		/// <param name="exp">过滤条件</param>
		/// <param name="orderBy">排序条件</param>
		/// <param name="orderDir">排序类型：desc(默认)/asc</param>
        /// <returns></returns>
        public ResultDto<T2> GetWithPages(QueryBase queryBase, Expression<Func<T2, bool>> exp, string orderBy, string orderDir = "desc")
        {
            using (var scope = _dbScopeFactory.CreateReadOnly())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var where = exp.Cast<T2, T1, bool>();
                var query = GetQuery(dbSet, where, orderBy, orderDir);

                var query_count = query.FutureCount();
                var query_list = query.Skip(queryBase.Start).Take(queryBase.Length).Future();
                var list = query_list.ToList();

                var dto = new ResultDto<T2>
                {
                    recordsTotal = query_count.Value,
                    data = Mapper.Map<List<T1>, List<T2>>(list)
                };
                return dto;
            }
        }

        /// <summary>
        ///  获取单条符合条件的  数据
        /// </summary>
        /// <param name="exp">条件表达式</param>
        /// <returns></returns>
        public T2 GetOne(Expression<Func<T2, bool>> exp)
        {
            using (var scope = _dbScopeFactory.CreateReadOnly())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var where = exp.Cast<T2, T1, bool>();
                var entity = dbSet.AsNoTracking().FirstOrDefault(where);

                return Mapper.Map<T1, T2>(entity);
            }
        }

        /// <summary>
        /// 获取数量
        /// </summary>
        /// <param name="exp"></param>
        /// <returns></returns>
        public int GetCount(Expression<Func<T2, bool>> exp)
        {
            using (var scope = _dbScopeFactory.CreateReadOnly())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var where = exp.Cast<T2, T1, bool>();
                var curCount = dbSet.AsNoTracking().Where(where).Count();

                return curCount;
            }
        }

        public List<T3> GetOne<T3>(string strSql, params object[] parameters)
        {
            using (var scope = _dbScopeFactory.CreateReadOnly())
            {
                var db = GetDb(scope);
                return db.Database.SqlQuery<T3>(strSql).ToList();
            }
        }






        public List<T2> Query<OrderKeyType>(Expression<Func<T2, bool>> exp,
            Expression<Func<T2, OrderKeyType>> orderExp, bool isDesc = true)
        {
            using (var scope = _dbScopeFactory.CreateReadOnly())
            {
                var db = GetDb(scope);
                var dbSet = GetDbSet(db);
                var where = exp.Cast<T2, T1, bool>();
                var order = orderExp.Cast<T2, T1, OrderKeyType>();
                var query = GetQuery(dbSet, where, order, isDesc);
                var list = query.ToList();
                return Mapper.Map<List<T1>, List<T2>>(list);
            }
        }
    }
}
