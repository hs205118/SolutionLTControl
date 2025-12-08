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

    #region 上传数据采集记录到服务器
    #region UploadCollectionRecords
    /// <summary>
    /// 上传数据采集记录到服务器
    /// </summary>
    [HttpPost]
    [Route("collection/upload")]
    public HttpResponseMessage UploadCollectionRecords([FromBody] SyncUploadRequest<DataCollectionRecordDto> request)
    {
        return UploadData("DataCollectionRecord", request.DeviceId, (SyncUploadResponse curResponse)
            =>
        {
            // ===== 步骤1: 批量查询所有相关的 Records 和 Packets =====
            var uploadRecordUIds = request.Records.Select(r => r.UId).ToList();

            // 批量查询现有的 Records
            var existingRecords = _dataCollectionRecordService
                .Query(r => uploadRecordUIds.Contains(r.UId), o => o.Id)
                .ToList();

            // 批量查询现有的 Packets
            var existingPackets = _dataCollectionPacketService
                .Query(p => uploadRecordUIds.Contains(p.DataCollectionRecordUId), o => o.Id)
                .ToList();

            string strUserName = User?.Identity?.Name ?? string.Empty;

            foreach (var record in request.Records)
            {
                try
                {
                    #region 校验 Packets 的完整性
                    {
                        bool hasPacketIntegrityIssue = false;
                        if (record.Packets != null && record.Packets.Any())
                        {
                            foreach (var packet in record.Packets)
                            {
                                if (packet.DataCollectionRecordUId != record.UId)
                                {
                                    hasPacketIntegrityIssue = true;
                                    break;
                                }
                            }
                        }

                        if (hasPacketIntegrityIssue)
                        {
                            curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version,"传入的数据校验失败"));
                            continue;
                        }
                    }
                    #endregion

                    #region 执行一条记录的插入或者更新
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
                        foreach (var curPacket in record.Packets)
                        {
                            var vFindPacket = existingPackets?.Find(s => s.UId == curPacket.UId);

                            if (vFindPacket == null
                            || vFindPacket.Version < curPacket.Version
                            )
                            {
                                //没有记录，直接添加
                                //有记录，版本不同，更新
                                DataCollectionPacketEntity packetEntity = _dataCollectionPacketService.MapperMap<DataCollectionPacketDto, DataCollectionPacketEntity>(curPacket);
                                packetEntity.UserName = strUserName;
                                packetEntity.ServerUpdateTime = DateTime.Now;
                                dbContext.Set<DataCollectionPacketEntity>().AddOrUpdate(packetEntity);
                            }
                            else
                            {
                                // 版本相同，跳过
                                curResponse.SkippedCount++;
                            }
                        }

                        dbContext.SaveChanges();
                    });
                    if (transactionSuccess)
                    {
                        curResponse.SuccessRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version,""));
                    }
                    else
                    {
                        curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version,"存储到数据库失败"));
                    }
                    #endregion
                }
                catch (Exception ex)
                {
                    #region 一条记录操作异常
                    curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId
                        , record.Version,"处理记录出现异常"));
                    #endregion
                }
            }
        });
    }
    #endregion

    #region UploadRawCollectionRecords
    /// <summary>
    /// 上传数据采集记录到服务器
    /// </summary>
    [HttpPost]
    [Route("rawCollection/upload")]
    public HttpResponseMessage UploadRawCollectionRecords([FromBody] SyncUploadRequest<RawDataCollectionRecordDto> request)
    {
        return UploadData("RawDataCollectionRecord", request.DeviceId, (SyncUploadResponse curResponse)
            =>
        {
            // ===== 步骤1: 批量查询所有相关的 Records 和 Packets =====
            var uploadRecordUIds = request.Records.Select(r => r.UId).ToList();

            // 批量查询现有的 Records
            var existingRecords = _rawDataCollectionRecordService
                .Query(r => uploadRecordUIds.Contains(r.UId), o => o.Id)
                .ToList();

            // 批量查询现有的 Packets
            var existingPackets = _rawDataCollectionPacketService
                .Query(p => uploadRecordUIds.Contains(p.RawDataCollectionRecordUId), o => o.Id)
                .ToList();

            string strUserName = User?.Identity?.Name ?? string.Empty;

            foreach (var record in request.Records)
            {
                try
                {
                    #region 校验 Packets 的完整性
                    {
                        bool hasPacketIntegrityIssue = false;
                        if (record.Packets != null && record.Packets.Any())
                        {
                            foreach (var packet in record.Packets)
                            {
                                if (packet.RawDataCollectionRecordUId != record.UId)
                                {
                                    hasPacketIntegrityIssue = true;
                                    break;
                                }
                            }
                        }

                        if (hasPacketIntegrityIssue)
                        {
                            curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version, "传入的数据校验失败"));
                            continue;
                        }
                    }
                    #endregion

                    #region 执行一条记录的插入或者更新
                    bool transactionSuccess = _rawDataCollectionRecordService.RunTransaction(dbContext =>
                    {
                        //判断是否是新纪录
                        var vDbRecord = existingRecords.Find(s => s.UId == record.UId);
                        if (vDbRecord == null
                        || record.Version > vDbRecord.Version
                        )
                        {
                            //没有记录，添加到数据库
                            var recordEntity = _rawDataCollectionRecordService.MapperMap<RawDataCollectionRecordDto, RawDataCollectionRecordEntity>(record);
                            recordEntity.ServerUpdateTime = DateTime.Now;
                            recordEntity.SyncStatus = 1;
                            //标记登录的用户
                            recordEntity.UserName = strUserName;

                            dbContext.Set<RawDataCollectionRecordEntity>().AddOrUpdate(recordEntity);
                        }
                        else
                        {
                            //不需要更新
                        }

                        //开始执行更新Packets
                        foreach (var curPacket in record.Packets)
                        {
                            var vFindPacket = existingPackets?.Find(s => s.UId == curPacket.UId);

                            if (vFindPacket == null
                            || vFindPacket.Version < curPacket.Version
                            )
                            {
                                //没有记录，直接添加
                                //有记录，版本不同，更新
                                RawDataCollectionPacketEntity packetEntity = _rawDataCollectionPacketService.MapperMap<RawDataCollectionPacketDto, RawDataCollectionPacketEntity>(curPacket);
                                packetEntity.UserName = strUserName;
                                packetEntity.ServerUpdateTime = DateTime.Now;
                                dbContext.Set<RawDataCollectionPacketEntity>().AddOrUpdate(packetEntity);
                            }
                            else
                            {
                                // 版本相同，跳过
                                curResponse.SkippedCount++;
                            }
                        }

                        dbContext.SaveChanges();
                    });
                    if (transactionSuccess)
                    {
                        curResponse.SuccessRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version, ""));
                    }
                    else
                    {
                        curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version, "存储到数据库失败"));
                    }
                    #endregion
                }
                catch (Exception ex)
                {
                    #region 一条记录操作异常
                    curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId
                        , record.Version, "处理记录出现异常"));
                    #endregion
                }
            }
        });
    }
    #endregion

    #region UploadInspectionRecords
    /// <summary>
    /// UploadInspectionRecords
    /// </summary>
    /// <param name="request"></param>
    /// <returns></returns>
    [HttpPost]
    [Route("inspection/upload")]
    public HttpResponseMessage UploadInspectionRecords([FromBody] SyncUploadRequest<DataInspectionRecordDto> request)
    {
        return UploadData("DataInspectionRecord", request.DeviceId, (SyncUploadResponse curResponse)
            =>
        {
            // ===== 步骤1: 批量查询所有相关的 Records 和 Packets =====
            var uploadRecordUIds = request.Records.Select(r => r.UId).ToList();
            var ids = uploadRecordUIds?.Where(id => !string.IsNullOrEmpty(id)).ToList() ?? new List<string>();

            var existingRecords222 = _dataInspectionRecordService
           .Query(p=>!p.IsDeleted,o=>o.Id);

            // 批量查询现有的 Records
            var existingRecords = _dataInspectionRecordService
            .Query(p => p.UId != null && ids.Contains(p.UId), o => o.Id)
                .ToList();

            var existingPoints = _dataInspectionPointService
                .Query(p => p.DataInspectionRecordUId != null && ids.Contains(p.DataInspectionRecordUId), o => o.Id)
                ?.ToList();

            // 批量查询现有的 Packets
            var vPointsUId = existingPoints.Select(s => s.UId);
            var existingPackets = _dataInspectionPacketService
                .Query(p => vPointsUId.Contains(p.DataInspectionPointUId), o => o.Id)
                .ToList();

            string strUserName = User?.Identity?.Name ?? string.Empty;

            foreach (var record in request.Records)
            {
                try
                {
                    #region 校验 Packets 的完整性
                    {
                        bool hasPacketIntegrityIssue = false;
                        if (record.Points != null && record.Points.Any())
                        {
                            foreach (var point in record.Points)
                            {
                                if (point.DataInspectionRecordUId != record.UId)
                                {
                                    hasPacketIntegrityIssue = true;
                                    break;
                                }
                                if (point.Packets != null && point.Packets.Any())
                                {
                                    foreach (var packet in point.Packets)
                                    {
                                        if (packet.DataInspectionPointUId != point.UId)
                                        {
                                            hasPacketIntegrityIssue = true;
                                            break;
                                        }
                                    }
                                }
                                if(hasPacketIntegrityIssue)
                                {
                                    break;
                                }
                            }
                        }

                        if (hasPacketIntegrityIssue)
                        {
                            curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version, "传入的数据校验失败"));
                            continue;
                        }
                    }
                    #endregion

                    #region 执行一条记录的插入或者更新
                    bool transactionSuccess = _dataInspectionRecordService.RunTransaction(dbContext =>
                    {
                        //判断是否是新纪录
                        var vDbRecord = existingRecords.Find(s => s.UId == record.UId);
                        if (vDbRecord == null
                        || record.Version > vDbRecord.Version
                        )
                        {
                            //没有记录，添加到数据库
                            var recordEntity = _dataInspectionRecordService.MapperMap<DataInspectionRecordDto, DataInspectionRecordEntity>(record);
                            recordEntity.ServerUpdateTime = DateTime.Now;
                            recordEntity.SyncStatus = 1;
                            //标记登录的用户
                            recordEntity.UserName = strUserName;

                            dbContext.Set<DataInspectionRecordEntity>().AddOrUpdate(recordEntity);
                        }
                        else
                        {
                            //不需要更新
                        }

                        //开始执行更新Packets
                        foreach (var curPoint in record.Points)
                        {
                            var vFindPoint = existingPoints?.Find(s => s.UId == curPoint.UId);

                            if (vFindPoint == null
                            || vFindPoint.Version < curPoint.Version
                            )
                            {
                                //没有记录，直接添加
                                //有记录，版本不同，更新
                                DataInspectionPointEntity packetEntity = _dataInspectionPointService.MapperMap<DataInspectionPointDto, DataInspectionPointEntity>(curPoint);
                                packetEntity.UserName = strUserName;
                                packetEntity.ServerUpdateTime = DateTime.Now;
                                dbContext.Set<DataInspectionPointEntity>().AddOrUpdate(packetEntity);
                            }
                            else
                            {
                                // 版本相同，跳过
                                curResponse.SkippedCount++;
                            }

                            foreach (var curPacket in curPoint.Packets)
                            {
                                var vFindPacket = existingPackets?.Find(s => s.UId == curPacket.UId);

                                if (vFindPacket == null
                                || vFindPacket.Version < curPacket.Version
                                )
                                {
                                    //没有记录，直接添加
                                    //有记录，版本不同，更新
                                    DataInspectionPacketEntity packetEntity = _dataInspectionPacketService.MapperMap<DataInspectionPacketDto, DataInspectionPacketEntity>(curPacket);
                                    packetEntity.UserName = strUserName;
                                    packetEntity.ServerUpdateTime = DateTime.Now;
                                    dbContext.Set<DataInspectionPacketEntity>().AddOrUpdate(packetEntity);
                                }
                                else
                                {
                                    // 版本相同，跳过
                                    curResponse.SkippedCount++;
                                }
                            }
                        }

                        dbContext.SaveChanges();
                    });
                    if (transactionSuccess)
                    {
                        curResponse.SuccessRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version, ""));
                    }
                    else
                    {
                        curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId, record.Version, "存储到数据库失败"));
                    }
                    #endregion
                }
                catch (Exception ex)
                {
                    #region 一条记录操作异常
                    curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(record.UId
                        , record.Version, "处理记录出现异常"));
                    #endregion
                }
            }
        });
    }
    #endregion

    #region 通用方法
    private HttpResponseMessage UploadData(string strTableName,string strDeviceId
        ,Action<SyncUploadResponse> actionRun)
    {
        string strUserName = User?.Identity?.Name ?? string.Empty;
        if(strUserName == string.Empty)
        {
            SyncUploadResponse curResponseRet = new SyncUploadResponse() 
            {
                Success = false,
                Message = "Not login"
            };
            return ReturnJson(curResponseRet);
        }

        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Upload", strTableName, strUserName, strDeviceId);
        SyncUploadResponse curResponse = new SyncUploadResponse() { };
        try
        {
            actionRun(curResponse);
            

            // 判断整体是否成功：只有没有失败记录时才算成功
            bool overallSuccess = curResponse.FailedRecordUIds.Count == 0;

            syncLog.RecordCount = curResponse.NewCount + curResponse.UpdatedCount;
            syncLog.Status = overallSuccess ? "Success" : (curResponse.SuccessRecordUIds.Count > 0 ? "Partial" : "Failed");
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            syncLog.Details = JsonConvert.SerializeObject(new
            {
                NewCount = curResponse.NewCount,
                UpdatedCount = curResponse.UpdatedCount,
                SkippedCount = curResponse.SkippedCount,
                SuccessCount = curResponse.SuccessRecordUIds.Count,
                FailedCount = curResponse.FailedRecordUIds.Count
            });
            _syncLogService.Add(syncLog);
            curResponse.Success = true;
        }
        catch (Exception ex)
        {
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);
            curResponse.Success = false;
        }
        finally
        {
            stopwatch.Stop();
        }
        return ReturnJson(curResponse);
    }
    #endregion
    #endregion

    #region 下载数据

    #region DownloadCommon
    private HttpResponseMessage DownloadCommon<TDto>(
        IServiceBaseCommon<TDto> service
        ,DateTime? lastSyncTime
        , int nMaxQty = 100)
        where TDto : BaseSyncDto
    {
        string strUserCode = User?.Identity?.Name ?? string.Empty;
        #region 需要先登录
        {
            if (strUserCode == string.Empty)
            {
                SyncDownloadResponse<TDto> curResponseRet = new SyncDownloadResponse<TDto>()
                {
                    Success = false,
                    Message = "Not login"
                };
                return ReturnJson(curResponseRet);
            }
        }
        #endregion

        Expression<Func<TDto, bool>> whereExp = s => !s.IsDeleted;

        #region 过滤
        if (lastSyncTime != null && lastSyncTime.HasValue)
        {
            var currentExp = whereExp;
            whereExp = s => currentExp.Compile()(s) &&
                s.ServerUpdateTime > lastSyncTime;
        }

        // 用户过滤（如果提供）
        {
            var currentExp = whereExp;
            whereExp = s => currentExp.Compile()(s) &&
                (s.UserCode == strUserCode);
        }
        #endregion

        var vData = service.Query(whereExp, s => s.ServerUpdateTime)
                 .Take(10)
                    .ToList();
        SyncDownloadResponse<TDto> curResponseRet = new SyncDownloadResponse<TDto>()
        {
            Success = true,
            TotalCount = (vData==null)?0: vData.Count,
            Message = "No records found",
            Data = vData
        };
        return ReturnJson(curResponseRet);
    }
    #endregion

    #region DownloadCollectionPackets
    [HttpPost]
    [Route("collectionPackets/download")]
    public HttpResponseMessage DownloadCollectionPackets([FromBody] SyncDownloadRequest request)
    {
        return DownloadCommon(_dataCollectionPacketService, request.LastSyncTime);
    }
    #endregion

    #region DownloadCollectionRecords
    [HttpPost]
    [Route("collectionRecords/download")]
    public HttpResponseMessage DownloadCollectionRecords([FromBody] SyncDownloadRequest request)
    {
        return DownloadCommon(_dataCollectionRecordService, request.LastSyncTime);
    }
    #endregion

    #region DownloadRawCollectionPackets
    [HttpPost]
    [Route("rawCollectionPackets/download")]
    public HttpResponseMessage DownloadRawCollectionPackets([FromBody] SyncDownloadRequest request)
    {
        return DownloadCommon(_rawDataCollectionPacketService, request.LastSyncTime);
    }
    #endregion

    #region DownloadRawCollectionRecords
    [HttpPost]
    [Route("rawCollectionRecords/download")]
    public HttpResponseMessage DownloadRawCollectionRecords([FromBody] SyncDownloadRequest request)
    {
        return DownloadCommon(_rawDataCollectionRecordService, request.LastSyncTime);
    }
    #endregion

    #region DownloadDataInspectionPackets
    [HttpPost]
    [Route("inspectionPackets/download")]
    public HttpResponseMessage DownloadDataInspectionPackets([FromBody] SyncDownloadRequest request)
    {
        return DownloadCommon(_dataInspectionPacketService, request.LastSyncTime);
    }
    #endregion

    #region DownloadDataInspectionPoints
    [HttpPost]
    [Route("inspectionPoints/download")]
    public HttpResponseMessage DownloadDataInspectionPoints([FromBody] SyncDownloadRequest request)
    {
        return DownloadCommon(_dataInspectionPointService, request.LastSyncTime);
    }
    #endregion

    #region DownloadDataInspectionRecords
    [HttpPost]
    [Route("inspectionRecords/download")]
    public HttpResponseMessage DownloadDataInspectionRecords([FromBody] SyncDownloadRequest request)
    {
        return DownloadCommon(_dataInspectionRecordService, request.LastSyncTime);
    }
    #endregion

    #endregion




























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
                    (s.UserCode == userName || string.IsNullOrEmpty(s.UserCode));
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


    #endregion

    #region 数据采集记录同步

    /// <summary>
    /// 下载数据采集记录（增量同步）
    /// </summary>
    

    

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
                    (s.UserCode == uName || string.IsNullOrEmpty(s.UserCode));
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