// 修改时间：2026-03-30  修改原因：新增错误日志服务接口
using LTControlServer.Service.Dto;

namespace LTControlServer.Service.Abstracts
{
    public interface IErrorLogService : IServiceBaseCommon<ErrorLogDto>
    {
    }
}
