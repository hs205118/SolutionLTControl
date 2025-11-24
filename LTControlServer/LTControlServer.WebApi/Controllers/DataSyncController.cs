using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.WebApi.Models;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Linq.Expressions;
using System.Net;
using System.Net.Http;
using System.Web.Http;

/// <summary>
/// 数据同步控制器
/// </summary>
[Authorize]
[RoutePrefix("api/dataSync")]
public class DataSyncController : ApiController
{
    private readonly IDataCollectionRecordService _dataCollectionRecordService;
    private readonly IDataCollectionPacketService _dataCollectionPacketService;
    private readonly IRawDataCollectionRecordService _rawDataCollectionRecordService;
    private readonly IRawDataCollectionPacketService _rawDataCollectionPacketService;
    private readonly IDataInspectionRecordService _dataInspectionRecordService;
    private readonly IDataInspectionPointService _dataInspectionPointService;
    private readonly IDataInspectionPacketService _dataInspectionPacketService;
    private readonly ISyncLogService _syncLogService;

    public DataSyncController(
        IDataCollectionRecordService collectionService,
        IDataCollectionPacketService packetService,
        IRawDataCollectionRecordService rawCollectionService,
        IRawDataCollectionPacketService rawPacketService,
        IDataInspectionRecordService inspectionService,
        IDataInspectionPointService pointService,
        IDataInspectionPacketService inspectionPacketService,
        ISyncLogService syncLogService)
    {
        _dataCollectionRecordService = collectionService;
        _dataCollectionPacketService = packetService;
        _rawDataCollectionRecordService = rawCollectionService;
        _rawDataCollectionPacketService = rawPacketService;
        _dataInspectionRecordService = inspectionService;
        _dataInspectionPointService = pointService;
        _dataInspectionPacketService = inspectionPacketService;
        _syncLogService = syncLogService;
    }


    #region 通用同步模板方法

    /// <summary>
    /// 下载数据的通用方法（基于 ServerUpdateTime 增量同步）
    /// </summary>
    private HttpResponseMessage DownloadData<TDto>(
        IServiceBaseCommon<TDto> service,
        string tableName,
        SyncDownloadRequest request,
        Func<List<TDto>, List<TDto>> loadRelatedData = null,
        Expression<Func<TDto, bool>> additionalFilter = null)
        where TDto : BaseSyncDto
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Download", tableName, request.UserName, request.DeviceId);

        try
        {
            // 构建基础查询条件：未删除 + ServerUpdateTime > LastSyncTime
            Expression<Func<TDto, bool>> whereExp = s => !s.IsDeleted;

            if (request.LastSyncTime.HasValue)
            {
                var lastSyncTime = request.LastSyncTime.Value;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) &&
                    s.ServerUpdateTime > lastSyncTime;
            }

            // 用户过滤（如果提供）
            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) &&
                    (s.UserName == userName || string.IsNullOrEmpty(s.UserName));
            }

            // 附加过滤条件
            if (additionalFilter != null)
            {
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && additionalFilter.Compile()(s);
            }

            // 按 ServerUpdateTime 排序并分页
            var records = service.Query(whereExp, o => o.ServerUpdateTime)
                .Skip(request.Page * request.PageSize)
                .Take(request.PageSize)
                .ToList();

            // 加载关联数据（如 Packets、Points）
            if (loadRelatedData != null)
            {
                records = loadRelatedData(records);
            }

            // 获取最后一条记录的 ServerUpdateTime
            DateTime? lastRecordTime = null;
            if (records.Any())
            {
                lastRecordTime = records.Last().ServerUpdateTime;
            }

            stopwatch.Stop();
            syncLog.RecordCount = records.Count;
            syncLog.Status = "Success";
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            syncLog.Details = JsonConvert.SerializeObject(new
            {
                Page = request.Page,
                PageSize = request.PageSize,
                RecordCount = records.Count,
                LastRecordTime = lastRecordTime
            });
            _syncLogService.Add(syncLog);

            return ReturnJson(new SyncDownloadResponse<TDto>
            {
                Success = true,
                Data = records,
                ServerTime = DateTime.Now,
                LastRecordTime = lastRecordTime,
                HasMore = records.Count == request.PageSize,
                Message = $"成功获取 {records.Count} 条记录"
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new SyncDownloadResponse<TDto>
            {
                Success = false,
                Message = $"同步失败: {ex.Message}"
            });
        }
    }

    /// <summary>
    /// 上传数据的通用方法
    /// </summary>
    private HttpResponseMessage UploadData<TDto>(
        IServiceBaseCommon<TDto> service,
        string tableName,
        SyncUploadRequest<TDto> request,
        Action<TDto, TDto> updateFields = null,
        Action<TDto> deleteRelatedData = null,
        Action<TDto> addRelatedData = null)
        where TDto : BaseSyncDto
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Upload", tableName, request.UserName, request.DeviceId);

        try
        {
            int newCount = 0;
            int updatedCount = 0;
            int skippedCount = 0;
            var errors = new List<SyncError>();

            foreach (var record in request.Records)
            {
                try
                {
                    var existing = service.GetOne(s => s.UId == record.UId);

                    if (existing == null)
                    {
                        // 新记录
                        record.ServerUpdateTime = DateTime.Now;
                        //record.SyncStatus = 1;

                        // 添加关联数据
                        addRelatedData?.Invoke(record);

                        service.Add(record);
                        newCount++;
                    }
                    else
                    {
                        // 更新记录 - 客户端数据更新时间更新时才覆盖
                        if (record.UpdateTime > existing.UpdateTime)
                        {
                            // 更新字段
                            if (updateFields != null)
                            {
                                updateFields(existing, record);
                            }
                            else
                            {
                                // 默认更新策略：复制常用字段
                                existing.UserName = record.UserName;
                                existing.DataStatus = record.DataStatus;
                            }

                            existing.UpdateTime = record.UpdateTime;
                            existing.ServerUpdateTime = DateTime.Now;
                            existing.SyncStatus = 1;

                            // 删除旧关联数据
                            deleteRelatedData?.Invoke(existing);

                            // 添加新关联数据
                            addRelatedData?.Invoke(record);

                            service.Update(existing);
                            updatedCount++;
                        }
                        else
                        {
                            skippedCount++;
                        }
                    }
                }
                catch (Exception ex)
                {
                    errors.Add(new SyncError
                    {
                        UId = record.UId,
                        Message = ex.Message
                    });
                }
            }

            stopwatch.Stop();
            syncLog.RecordCount = newCount + updatedCount;
            syncLog.Status = errors.Any() ? "Partial" : "Success";
            syncLog.ErrorMessage = errors.Any() ? string.Join("; ", errors.Select(e => $"{e.UId}:{e.Message}")) : null;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            syncLog.Details = JsonConvert.SerializeObject(new
            {
                NewCount = newCount,
                UpdatedCount = updatedCount,
                SkippedCount = skippedCount,
                ErrorCount = errors.Count
            });
            _syncLogService.Add(syncLog);

            return ReturnJson(new SyncUploadResponse
            {
                Success = true,
                NewCount = newCount,
                UpdatedCount = updatedCount,
                SkippedCount = skippedCount,
                ErrorCount = errors.Count,
                Errors = errors,
                ServerTime = DateTime.Now,
                Message = $"成功同步 {newCount + updatedCount} 条记录"
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new SyncUploadResponse
            {
                Success = false,
                Message = $"同步失败: {ex.Message}"
            });
        }
    }

    #endregion

    #region 数据采集记录同步

    /// <summary>
    /// 下载数据采集记录（增量同步）
    /// </summary>
    [HttpPost]
    [Route("collection/download")]
    public HttpResponseMessage DownloadCollectionRecords([FromBody] SyncDownloadRequest request)
    {
        return DownloadData(
            _dataCollectionRecordService,
            "DataCollectionRecord",
            request,
            loadRelatedData: records =>
            {
                // 加载关联的 Packets
                foreach (var record in records)
                {
                    record.Packets = _dataCollectionPacketService.Query(
                        p => p.DataCollectionRecordUId == record.UId && !p.IsDeleted,
                        o => o.CreateDateTime);
                }
                return records;
            });
    }

    /// <summary>
    /// 上传数据采集记录到服务器
    /// </summary>
    [HttpPost]
    [Route("collection/upload")]
    public HttpResponseMessage UploadCollectionRecords([FromBody] SyncUploadRequest<DataCollectionRecordDto> request)
    {
        return UploadData(
            _dataCollectionRecordService,
            "DataCollectionRecord",
            request,
            updateFields: (existing, record) =>
            {
                existing.ShowName = record.ShowName;
                existing.MtCode = record.MtCode;
                existing.MtName = record.MtName;
                existing.UniteCode = record.UniteCode;
                existing.UniteName = record.UniteName;
                existing.UserName = record.UserName;
                existing.DataStatus = record.DataStatus;
            },
            deleteRelatedData: existing =>
            {
                // 删除旧的 Packets
                var oldPackets = _dataCollectionPacketService.Query(
                    p => p.DataCollectionRecordUId == existing.UId,
                    o => o.Id);
                foreach (var packet in oldPackets)
                {
                    _dataCollectionPacketService.Delete(packet.Id);
                }
            },
            addRelatedData: record =>
            {
                // 添加新的 Packets
                if (record.Packets != null && record.Packets.Any())
                {
                    foreach (var packet in record.Packets)
                    {
                        packet.DataCollectionRecordUId = record.UId;
                        packet.ServerUpdateTime = DateTime.Now;
                        _dataCollectionPacketService.Add(packet);
                    }
                }
            });
    }

    #endregion

    #region 原始数据采集记录同步

    /// <summary>
    /// 下载原始数据采集记录（增量同步）
    /// </summary>
    [HttpPost]
    [Route("rawCollection/download")]
    public HttpResponseMessage DownloadRawCollectionRecords([FromBody] SyncDownloadRequest request)
    {
        return DownloadData(
            _rawDataCollectionRecordService,
            "RawDataCollectionRecord",
            request,
            loadRelatedData: records =>
            {
                foreach (var record in records)
                {
                    record.Packets = _rawDataCollectionPacketService.Query(
                        p => p.RawDataCollectionRecordUId == record.UId && !p.IsDeleted,
                        o => o.CreateDateTime);
                }
                return records;
            });
    }

    /// <summary>
    /// 上传原始数据采集记录到服务器
    /// </summary>
    [HttpPost]
    [Route("rawCollection/upload")]
    public HttpResponseMessage UploadRawCollectionRecords([FromBody] SyncUploadRequest<RawDataCollectionRecordDto> request)
    {
        return UploadData(
            _rawDataCollectionRecordService,
            "RawDataCollectionRecord",
            request,
            updateFields: (existing, record) =>
            {
                existing.ShowName = record.ShowName;
                existing.UserName = record.UserName;
                existing.DataStatus = record.DataStatus;
            },
            deleteRelatedData: existing =>
            {
                var oldPackets = _rawDataCollectionPacketService.Query(
                    p => p.RawDataCollectionRecordUId == existing.UId,
                    o => o.Id);
                foreach (var packet in oldPackets)
                {
                    _rawDataCollectionPacketService.Delete(packet.Id);
                }
            },
            addRelatedData: record =>
            {
                if (record.Packets != null && record.Packets.Any())
                {
                    foreach (var packet in record.Packets)
                    {
                        packet.RawDataCollectionRecordUId = record.UId;
                        packet.ServerUpdateTime = DateTime.Now;
                        _rawDataCollectionPacketService.Add(packet);
                    }
                }
            });
    }

    #endregion

    #region 巡检记录同步

    /// <summary>
    /// 下载巡检记录（增量同步，只同步已完成的记录）
    /// </summary>
    [HttpPost]
    [Route("inspection/download")]
    public HttpResponseMessage DownloadInspectionRecords([FromBody] SyncDownloadRequest request)
    {
        return DownloadData(
            _dataInspectionRecordService,
            "DataInspectionRecord",
            request,
            loadRelatedData: records =>
            {
                foreach (var record in records)
                {
                    // 加载检查点
                    record.Points = _dataInspectionPointService.Query(
                        p => p.DataInspectionRecordUId == record.UId && !p.IsDeleted,
                        o => o.PointOrder);

                    // 加载检查点的数据包
                    foreach (var point in record.Points)
                    {
                        point.Packets = _dataInspectionPacketService.Query(
                            pk => pk.DataInspectionPointUId == point.UId && !pk.IsDeleted,
                            o => o.CreateDateTime);
                    }
                }
                return records;
            },
            additionalFilter: s => s.DataStatus == 1); // 只同步已完成的记录
    }

    /// <summary>
    /// 上传巡检记录到服务器
    /// </summary>
    [HttpPost]
    [Route("inspection/upload")]
    public HttpResponseMessage UploadInspectionRecords([FromBody] SyncUploadRequest<DataInspectionRecordDto> request)
    {
        return UploadData(
            _dataInspectionRecordService,
            "DataInspectionRecord",
            request,
            updateFields: (existing, record) =>
            {
                existing.InspectionName = record.InspectionName;
                existing.InspectionPerson = record.InspectionPerson;
                existing.InspectionTime = record.InspectionTime;
                existing.Location = record.Location;
                existing.InspectionMark = record.InspectionMark;
                existing.Photo = record.Photo;
                existing.DataStatus = record.DataStatus;
                existing.UserName = record.UserName;
            },
            deleteRelatedData: existing =>
            {
                // 删除旧的检查点和数据包
                var oldPoints = _dataInspectionPointService.Query(
                    p => p.DataInspectionRecordUId == existing.UId,
                    o => o.Id);

                foreach (var point in oldPoints)
                {
                    var oldPackets = _dataInspectionPacketService.Query(
                        pk => pk.DataInspectionPointUId == point.UId,
                        o => o.Id);
                    foreach (var packet in oldPackets)
                    {
                        _dataInspectionPacketService.Delete(packet.Id);
                    }
                    _dataInspectionPointService.Delete(point.Id);
                }
            },
            addRelatedData: record =>
            {
                // 添加新的检查点和数据包
                if (record.Points != null && record.Points.Any())
                {
                    foreach (var point in record.Points)
                    {
                        point.DataInspectionRecordUId = record.UId;
                        point.ServerUpdateTime = DateTime.Now;
                        _dataInspectionPointService.Add(point);

                        if (point.Packets != null)
                        {
                            foreach (var packet in point.Packets)
                            {
                                packet.DataInspectionPointUId = point.UId;
                                packet.ServerUpdateTime = DateTime.Now;
                                _dataInspectionPacketService.Add(packet);
                            }
                        }
                    }
                }
            });
    }

    #endregion

    #region 同步统计接口

    /// <summary>
    /// 获取同步统计信息
    /// </summary>
    [HttpGet]
    [Route("summary")]
    public HttpResponseMessage GetSyncSummary(string userName = null)
    {
        try
        {
            var summaries = new List<TableSyncSummary>
                {
                    GetTableSyncSummary(_dataCollectionRecordService, "DataCollectionRecord", userName),
                    GetTableSyncSummary(_rawDataCollectionRecordService, "RawDataCollectionRecord", userName),
                    GetTableSyncSummary(_dataInspectionRecordService, "DataInspectionRecord", userName)
                };

            return ReturnJson(new
            {
                success = true,
                data = summaries,
                serverTime = DateTime.Now,
                message = "成功获取同步统计信息"
            });
        }
        catch (Exception ex)
        {
            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 获取指定表的同步摘要
    /// </summary>
    private TableSyncSummary GetTableSyncSummary<TDto>(
        IServiceBaseCommon<TDto> service,
        string tableName,
        string userName)
        where TDto : BaseSyncDto
    {
        try
        {
            Expression<Func<TDto, bool>> whereExp = s => !s.IsDeleted;

            if (!string.IsNullOrEmpty(userName))
            {
                var uName = userName;
                whereExp = s => !s.IsDeleted &&
                    (s.UserName == uName || string.IsNullOrEmpty(s.UserName));
            }

            var allRecords = service.Query(whereExp, o => o.Id);
            var totalCount = allRecords.Count;
            var syncedCount = allRecords.Count(r => r.SyncStatus == 1);
            var unsyncedCount = totalCount - syncedCount;

            // 获取最新的 ServerUpdateTime
            var latestRecord = allRecords
                .Where(r => r.ServerUpdateTime.HasValue)
                .OrderByDescending(r => r.ServerUpdateTime)
                .FirstOrDefault();

            return new TableSyncSummary
            {
                TableName = tableName,
                TotalCount = totalCount,
                SyncedCount = syncedCount,
                UnsyncedCount = unsyncedCount,
                LatestServerUpdateTime = latestRecord?.ServerUpdateTime
            };
        }
        catch (Exception)
        {
            return new TableSyncSummary
            {
                TableName = tableName,
                TotalCount = 0,
                SyncedCount = 0,
                UnsyncedCount = 0,
                LatestServerUpdateTime = null
            };
        }
    }

    #endregion

    #region 辅助方法

    /// <summary>
    /// 创建同步日志
    /// </summary>
    private SyncLogDto CreateSyncLog(string syncType, string tableName, string userName, string deviceId)
    {
        return new SyncLogDto
        {
            UId = Guid.NewGuid().ToString("N"),
            SyncTime = DateTime.Now,
            SyncType = syncType,
            TableName = tableName,
            UserName = userName ?? string.Empty,
            DeviceId = deviceId ?? string.Empty
        };
    }

    /// <summary>
    /// 返回JSON响应
    /// </summary>
    private HttpResponseMessage ReturnJson(object data)
    {
        return Request.CreateResponse(HttpStatusCode.OK, data);
    }

    #endregion


}

#region 附加请求模型

/// <summary>
/// 清理请求
/// </summary>
public class CleanupRequest
{
    public DateTime? BeforeDate { get; set; }
}

/// <summary>
/// 批量更新状态请求
/// </summary>
public class BatchUpdateStatusRequest
{
    public List<string> UIds { get; set; } = new List<string>();
    public int SyncStatus { get; set; }
}

#endregion