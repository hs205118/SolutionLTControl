using LTControlServer.Entity;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.WebApi.Models;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Data.Entity.Migrations;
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

                        // 添加关联数据
                        addRelatedData?.Invoke(record);

                        service.Add(record);
                        newCount++;
                    }
                    else
                    {
                        // 更新记录 - 客户端数据更新时间更新时才覆盖
                        if (record.UpdateDateTime > existing.UpdateDateTime)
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
                            }

                            existing.UpdateDateTime = record.UpdateDateTime;
                            existing.ServerUpdateTime = DateTime.Now;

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
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Upload", "DataCollectionRecord", request.UserName, request.DeviceId);
        string strUserName = User?.Identity?.Name ?? string.Empty;
        try
        {
            int newCount = 0;
            int updatedCount = 0;
            int skippedCount = 0;
            var errors = new List<SyncError>();
            var successRecordUIds = new List<string>();
            var failedRecordUIds = new List<string>();

            // ===== 步骤1: 批量查询所有相关的 Records 和 Packets =====
            var uploadRecordUIds = request.Records.Select(r => r.UId).ToList();

            // 批量查询现有的 Records
            var existingRecords = _dataCollectionRecordService
                .Query(r => uploadRecordUIds.Contains(r.UId), o => o.Id)
                .ToList();

            // 创建字典便于快速查找
            var existingRecordsDict = existingRecords.ToDictionary(r => r.UId, r => r);

            // 批量查询现有的 Packets
            var existingPackets = _dataCollectionPacketService
                .Query(p => uploadRecordUIds.Contains(p.DataCollectionRecordUId), o => o.Id)
                .ToList();

            // 按 RecordUId 分组
            var existingPacketsDict = existingPackets
                .GroupBy(p => p.DataCollectionRecordUId)
                .ToDictionary(g => g.Key, g => g.ToList());

            // ===== 步骤2: 在内存中进行完整性校验和版本对比 =====
            var recordsToProcess = new List<(DataCollectionRecordDto uploadRecord, DataCollectionRecordDto existingRecord, bool isNew)>();

            foreach (var record in request.Records)
            {
                try
                {
                    // 1. 校验 Packets 的完整性
                    bool hasPacketIntegrityIssue = false;
                    if (record.Packets != null && record.Packets.Any())
                    {
                        foreach (var packet in record.Packets)
                        {
                            if (packet.DataCollectionRecordUId != record.UId)
                            {
                                hasPacketIntegrityIssue = true;
                                errors.Add(new SyncError
                                {
                                    UId = record.UId,
                                    Message = $"Packet UId 不匹配: Packet的DataCollectionRecordUId({packet.DataCollectionRecordUId}) 与 Record的UId({record.UId}) 不一致",
                                    ErrorType = "PacketMismatch"
                                });
                                break;
                            }
                        }
                    }

                    if (hasPacketIntegrityIssue)
                    {
                        failedRecordUIds.Add(record.UId);
                        continue;
                    }

                    bool transactionSuccess = _dataCollectionRecordService.RunTransaction(dbContext =>
                    {
                        //判断是否是新纪录
                        var vDbRecord = existingRecords.Find(s => s.UId == record.UId);
                        if (vDbRecord == null
                        || record.Version > vDbRecord.Version
                        )
                        {
                            //没有记录，添加到数据库
                            var recordEntity = _dataCollectionRecordService.MapperMap<DataCollectionRecordDto, DataCollectionRecordEntity>(record);
                            recordEntity.ServerUpdateTime = DateTime.Now;
                            recordEntity.SyncStatus = 1;
                            //标记登录的用户
                            recordEntity.UserName = strUserName;

                            dbContext.Set<DataCollectionRecordEntity>().AddOrUpdate(recordEntity);
                        }
                        else
                        {
                            //不需要更新
                        }

                        //开始执行更新Packets
                        foreach(var curPacket in record.Packets)
                        {
                            var vFindPacket = vDbRecord?.Packets?.Find(s => s.UId == curPacket.UId);

                            if (vFindPacket == null
                            || vFindPacket.Version < curPacket.Version
                            )
                            {
                                //没有记录，直接添加
                                //有记录，版本不同，更新
                                DataCollectionPacketEntity packetEntity = _dataCollectionPacketService.MapperMap<DataCollectionPacketDto, DataCollectionPacketEntity>(curPacket);
                                packetEntity.UserName = strUserName;
                                packetEntity.ServerUpdateTime = DateTime.Now;
                                //dbContext.Set<DataCollectionPacketEntity>().AddOrUpdate(packetEntity);
                            }
                            else
                            { 
                                // 版本相同，跳过
                                skippedCount++;
                            }
                        }

                        dbContext.SaveChanges();
                    });
                }
                catch (Exception ex)
                {
                    errors.Add(new SyncError
                    {
                        UId = record.UId,
                        Message = $"预处理失败: {ex.Message}",
                        ErrorType = "Exception"
                    });
                    failedRecordUIds.Add(record.UId);
                }
            }

            // ===== 步骤3: 使用事务逐个处理每条记录 =====
            foreach (var (uploadRecord, existingRecord, isNew) in recordsToProcess)
            {
                try
                {
                    // 为每条记录单独执行事务
                    bool transactionSuccess = false;

                    if (isNew)
                    {
                        // 新记录的事务处理
                        transactionSuccess = _dataCollectionRecordService.RunTransaction(dbContext =>
                        {
                            // 映射并添加主记录
                            var recordEntity = _dataCollectionRecordService.MapperMap<DataCollectionRecordDto, DataCollectionRecordEntity>(uploadRecord);
                            recordEntity.ServerUpdateTime = DateTime.Now;
                            recordEntity.SyncStatus = 1;
                            
                            dbContext.Set<DataCollectionRecordEntity>().Add(recordEntity);

                            // 添加关联的 Packets
                            if (uploadRecord.Packets != null && uploadRecord.Packets.Any())
                            {
                                foreach (var packet in uploadRecord.Packets)
                                {
                                    var packetEntity = _dataCollectionPacketService.MapperMap<DataCollectionPacketDto, DataCollectionPacketEntity>(packet);
                                    packetEntity.DataCollectionRecordUId = uploadRecord.UId;
                                    packetEntity.UserName = uploadRecord.UserName;
                                    packetEntity.ServerUpdateTime = DateTime.Now;
                                    dbContext.Set<DataCollectionPacketEntity>().Add(packetEntity);
                                }
                            }

                            dbContext.SaveChanges();
                        });

                        if (transactionSuccess)
                        {
                            newCount++;
                            successRecordUIds.Add(uploadRecord.UId);
                        }
                        else
                        {
                            throw new Exception("事务执行失败");
                        }
                    }
                    else
                    {
                        // 更新记录的事务处理
                        transactionSuccess = _dataCollectionRecordService.RunTransaction(dbContext =>
                        {
                            // 查询要更新的记录实体
                            var recordEntity = dbContext.Set<DataCollectionRecordEntity>()
                                .FirstOrDefault(r => r.UId == existingRecord.UId);

                            if (recordEntity != null)
                            {
                                // 更新字段
                                recordEntity.ShowName = uploadRecord.ShowName;
                                recordEntity.MtCode = uploadRecord.MtCode;
                                recordEntity.MtName = uploadRecord.MtName;
                                recordEntity.UniteCode = uploadRecord.UniteCode;
                                recordEntity.UniteName = uploadRecord.UniteName;
                                recordEntity.UserName = uploadRecord.UserName;
                                recordEntity.DataStatus = uploadRecord.DataStatus;
                                //recordEntity.UpdateTime = uploadRecord.UpdateTime;
                                recordEntity.ServerUpdateTime = DateTime.Now;
                                recordEntity.SyncStatus = 1;
                                recordEntity.Version = uploadRecord.Version;

                                // 删除旧的 Packets
                                var oldPackets = dbContext.Set<DataCollectionPacketEntity>()
                                    .Where(p => p.DataCollectionRecordUId == existingRecord.UId)
                                    .ToList();

                                foreach (var oldPacket in oldPackets)
                                {
                                    dbContext.Set<DataCollectionPacketEntity>().Remove(oldPacket);
                                }

                                // 添加新的 Packets
                                if (uploadRecord.Packets != null && uploadRecord.Packets.Any())
                                {
                                    foreach (var packet in uploadRecord.Packets)
                                    {
                                        var packetEntity = _dataCollectionPacketService.MapperMap<DataCollectionPacketDto, DataCollectionPacketEntity>(packet);
                                        packetEntity.DataCollectionRecordUId = uploadRecord.UId;
                                        packetEntity.UserName = uploadRecord.UserName;
                                        packetEntity.ServerUpdateTime = DateTime.Now;
                                        dbContext.Set<DataCollectionPacketEntity>().Add(packetEntity);
                                    }
                                }

                                dbContext.SaveChanges();
                            }
                            else
                            {
                                throw new Exception($"记录 {existingRecord.UId} 不存在");
                            }
                        });

                        if (transactionSuccess)
                        {
                            updatedCount++;
                            successRecordUIds.Add(uploadRecord.UId);
                        }
                        else
                        {
                            throw new Exception("事务执行失败");
                        }
                    }
                }
                catch (Exception ex)
                {
                    errors.Add(new SyncError
                    {
                        UId = uploadRecord.UId,
                        Message = $"事务处理失败: {ex.Message}",
                        ErrorType = "Exception"
                    });
                    failedRecordUIds.Add(uploadRecord.UId);
                }
            }

            stopwatch.Stop();

            // 判断整体是否成功：只有没有失败记录时才算成功
            bool overallSuccess = failedRecordUIds.Count == 0;

            syncLog.RecordCount = newCount + updatedCount;
            syncLog.Status = overallSuccess ? "Success" : (successRecordUIds.Count > 0 ? "Partial" : "Failed");
            syncLog.ErrorMessage = errors.Any() ? string.Join("; ", errors.Select(e => $"{e.UId}:{e.Message}")) : null;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            syncLog.Details = JsonConvert.SerializeObject(new
            {
                NewCount = newCount,
                UpdatedCount = updatedCount,
                SkippedCount = skippedCount,
                ErrorCount = errors.Count,
                SuccessCount = successRecordUIds.Count,
                FailedCount = failedRecordUIds.Count
            });
            _syncLogService.Add(syncLog);

            return ReturnJson(new SyncUploadResponse
            {
                Success = overallSuccess,
                NewCount = newCount,
                UpdatedCount = updatedCount,
                SkippedCount = skippedCount,
                ErrorCount = errors.Count,
                Errors = errors,
                SuccessRecordUIds = successRecordUIds,
                FailedRecordUIds = failedRecordUIds,
                ServerTime = DateTime.Now,
                Message = overallSuccess
                    ? $"成功同步 {newCount + updatedCount} 条记录"
                    : $"部分同步失败: 成功 {successRecordUIds.Count} 条，失败 {failedRecordUIds.Count} 条"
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
                Message = $"同步失败: {ex.Message}",
                FailedRecordUIds = request.Records.Select(r => r.UId).ToList()
            });
        }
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
                    record.SyncStatus = 1; // 标记为已同步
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
                existing.SyncStatus = 1; //更新同步状态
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
                    //_rawDataCollectionPacketService.Delete(packet.UId);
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
                existing.SyncStatus = 1;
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
                       // _dataInspectionPacketService.Delete(packet.UId);
                    }
                    //_dataInspectionPointService.Delete(point.UId);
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
            var syncedCount = allRecords.Count();
            var unsyncedCount = totalCount - syncedCount;

            // 获取最新的 ServerUpdateTime
            var latestRecord = allRecords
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