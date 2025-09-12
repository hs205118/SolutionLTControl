using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.Data.Entity;
using System.Linq;
using System.Linq.Expressions;
using System.Runtime.Remoting;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Abstracts
{
    /// <summary>
    /// 将部分通用的抽象出来
    /// 如增删改查
    /// </summary>
    /// <typeparam name="T"></typeparam>
    public interface IServiceBaseCommon<T> where T : class
    {
        /// <summary>
        /// 添加数据
        /// </summary>
        /// <param name="dto">对应xxxDto实体</param>
        /// <returns></returns>
        bool Add(T dto);

        /// <summary>
        /// 添加然后返回对应Id
        /// </summary>
        /// <param name="dto"></param>
        /// <returns></returns>
        T Add2(T dto);

        /// <summary>
        /// 批量添加数据
        /// </summary>
        /// <param name="models">xxxDto实体集合</param>
        /// <returns></returns>
        bool Add(List<T> models);

        /// <summary>
        /// 编辑
        /// </summary>
        /// <param name="dto">实体</param>
        /// <returns></returns>
        bool Update(T dto);

        /// <summary>
        /// 批量更新
        /// </summary>
        /// <param name="dto">实体集合</param>
        /// <returns></returns>
        bool Update(IEnumerable<T> dtos);

        /// <summary>
        /// 批量删除
        /// </summary>
        /// <param name="exp">条件表达式</param>
        /// <returns></returns>
        bool Delete(Expression<Func<T, bool>> exp);

        /// <summary>
        /// 做删除标记的方式执行删除
        /// </summary>
        /// <param name="exp"></param>
        /// <returns></returns>
        bool DeleteBySetTag(Expression<Func<T, bool>> exp);

        /// <summary>
        /// 通过id执行删除
        /// </summary>
        /// <param name="id"></param>
        /// <returns></returns>
        bool Delete(int id);

        /// <summary>
        /// 分页获取
        /// </summary>
        /// <param name="queryBase">QueryBase</param>
        /// <param name="exp">过滤条件</param>
        /// <param name="orderExp">排序条件</param>
        /// <param name="isDesc">是否是降序排列</param>
        /// <returns></returns>
        ResultDto<T> GetWithPages<OrderKeyType>(QueryBase queryBase, Expression<Func<T, bool>> exp, Expression<Func<T, OrderKeyType>> orderExp, bool isDesc = true);

        /// <summary>
        /// 分页获取Cate
        /// </summary>
        /// <param name="queryBase">QueryBase</param>
        /// <param name="exp">过滤条件</param>
        /// <param name="orderBy">排序条件</param>
        /// <param name="orderDir">是否是降序排列</param>
        /// <returns></returns>
        ResultDto<T> GetWithPages(QueryBase queryBase, Expression<Func<T, bool>> exp, string orderBy, string orderDir = "desc");

        /// <summary>
        ///  获取单条符合条件的 cate 数据
        /// </summary>
        /// <param name="exp">条件表达式</param>
        /// <returns></returns>
        T GetOne(Expression<Func<T, bool>> exp);

        /// <summary>
        /// 查询数量
        /// </summary>
        /// <param name="exp"></param>
        /// <returns></returns>
        int GetCount(Expression<Func<T, bool>> exp);


        List<T3> GetOne<T3>(string strSql, params object[] parameters);

        /// <summary>
        /// 获取当前用户的所有目录列表
        /// </summary>
        /// <returns></returns>
        List<T> Query<OrderKeyType>(Expression<Func<T, bool>> exp,
            Expression<Func<T, OrderKeyType>> orderExp, bool isDesc = true);

        /// <summary>
        /// 执行事务
        /// </summary>
        /// <param name="dbActions"></param>
        /// <returns></returns>
        bool RunTransaction(Action<DbContext> dbActions);

        /// <summary>
        /// 做实体转换，为了RunTransaction
        /// </summary>
        /// <typeparam name="TDto"></typeparam>
        /// <typeparam name="TEntity"></typeparam>
        /// <param name=""></param>
        /// <returns></returns>
        TEntity MapperMap<TDto, TEntity>(TDto tDto);
    }
}
