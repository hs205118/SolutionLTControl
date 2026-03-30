// 修改时间：2026-03-30  修改原因：新增错误日志服务实现
using LTControlServer.Core;
using LTControlServer.Entity;
using LTControlServer.Service.Dto;

namespace LTControlServer.Service.Abstracts
{
    public class ErrorLogService : ServiceBaseCommon<ErrorLogEntity, ErrorLogDto>, IDependency, IErrorLogService
    {
    }
}
