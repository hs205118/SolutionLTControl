using LTControlServer.Core.Extentions;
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
using System.Web.Security;
using System.Xml.Linq;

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

    #region 添加静态变量用于序列号生成
    private static long _sequenceNumber = 0;
    private static DateTime _lastTimestamp = DateTime.MinValue;
    private static readonly object _lock = new object();

    /// <summary>
    /// 生成唯一时间戳(精确到Ticks + 序列号)
    /// </summary>
    private DateTime GetUniqueServerUpdateTime()
    {
        lock (_lock)
        {
            var now = DateTime.Now;
            if (now <= _lastTimestamp)
            {
                // 如果时间相同或回退,增加Ticks
                _sequenceNumber++;
                now = _lastTimestamp.AddTicks(_sequenceNumber);
            }
            else
            {
                _sequenceNumber = 0;
                _lastTimestamp = now;
            }
            return now;
        }
    }
    #endregion




    #region 上传数据采集记录到服务器

    #region 同步删除操作
    [HttpPost]
    [Route("deletedRecords/upload")]
    public HttpResponseMessage UploadDeletedRecords([FromBody] SyncUploadRequest<DeletedRecordDto> request)
    {
        return UploadData("DeletedRecords", request.DeviceId, (SyncUploadResponse curResponse)
            =>
        {
            List<string> liTableName = new List<string>() { "DataCollectionRecord"
            ,"DataCollectionPacket","RawDataCollectionRecord","RawDataCollectionPacket"
            ,"DataInspectionRecord","DataInspectionPoint","DataInspectionPacket"};

            //不在这些表里面的ID直接标记成功
            var vIds = request.Records.Where(r => !liTableName.Contains(r.TableName)).Select(r => r.RecordUid).ToList();
            foreach(var curId in vIds)
            {
                curResponse.SuccessRecordUIds.Add(new SyncUploadResponseId(curId, 0, ""));
            }

            foreach (var curTableName in liTableName)
            {
                var curExecuteIds = request.Records.Where(s=>s.TableName == curTableName).Select(r => r.RecordUid).ToList();
                if(curExecuteIds.Count == 0)
                {
                    continue;
                }

                if (curTableName == "DataCollectionRecord")
                {
                    ExecuteDelete(_dataCollectionRecordService,curResponse, curExecuteIds);
                }
                else if (curTableName == "DataCollectionPacket")
                {
                    ExecuteDelete(_dataCollectionPacketService, curResponse, curExecuteIds);
                }
                else if(curTableName == "RawDataCollectionRecord")
                {
                    ExecuteDelete(_rawDataCollectionRecordService, curResponse, curExecuteIds);
                }
                else if (curTableName == "RawDataCollectionPacket")
                {
                    ExecuteDelete(_rawDataCollectionPacketService, curResponse, curExecuteIds);
                }
                else if (curTableName == "DataInspectionRecord")
                {
                    ExecuteDelete(_dataInspectionRecordService, curResponse, curExecuteIds);
                }
                else if (curTableName == "DataInspectionPoint")
                {
                    ExecuteDelete(_dataInspectionPointService, curResponse, curExecuteIds);
                }
                else if (curTableName == "DataInspectionPacket")
                {
                    ExecuteDelete(_dataInspectionPacketService, curResponse, curExecuteIds);
                }
            }
        });
    }

    #region 执行一个删除操作
    // 修改时间：2026-03-28  修改原因：修复已软删除的记录被误报为失败的问题，将已删除记录视为成功
    private void ExecuteDelete<T>(IServiceBaseCommon<T> serviceDelete, SyncUploadResponse curResponse
        ,List<string> curExecuteIds)
        where T: BaseSyncDto
    {
        var existingRecords = serviceDelete
                .Query(r => curExecuteIds.Contains(r.UId), o => o.Id)
                .ToList();

        var vNotExistIds = curExecuteIds.Where(id => !existingRecords.Any(r => r.UId == id)).ToList();
        if(vNotExistIds .Count > 0)
        {
            //有不存在的，直接标记为成功删除
            foreach(var curId in vNotExistIds)
            {
                curResponse.SuccessRecordUIds.Add(new SyncUploadResponseId(curId, 0, ""));
            }
        }

        // 分离已软删除的记录和未删除的记录
        var alreadyDeletedIds = existingRecords.Where(r => r.IsDeleted).Select(r => r.UId).ToList();
        var curIdsToDelete = existingRecords.Where(r => !r.IsDeleted).Select(r => r.UId).ToList();

        // 已软删除的记录直接标记为成功
        foreach (var curId in alreadyDeletedIds)
        {
            curResponse.SuccessRecordUIds.Add(new SyncUploadResponseId(curId, 0, ""));
        }

        if(curIdsToDelete.Count == 0)
        {
            //没有需要删除的，直接返回
            return;
        }

        bool bSuccess = serviceDelete.DeleteBySetTag(s => curIdsToDelete.Contains(s.UId));
        if(bSuccess)
        {
            foreach(var curId in curIdsToDelete)
            {
                curResponse.SuccessRecordUIds.Add(new SyncUploadResponseId(curId, 0, ""));
            }
            return;
        }
        //如果批量删除失败，则一个个删除
        foreach(var curId in curIdsToDelete)
        {
            bSuccess = serviceDelete.DeleteBySetTag(s => s.UId == curId);
            if(bSuccess)
            {
                curResponse.SuccessRecordUIds.Add(new SyncUploadResponseId(curId, 0, ""));
            }
            else
            {
                curResponse.FailedRecordUIds.Add(new SyncUploadResponseId(curId, 0, ""));
            }
        }
    }
    #endregion

    #endregion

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
                            recordEntity.ServerUpdateTime = GetUniqueServerUpdateTime();
                            recordEntity.SyncStatus = 1;
                            //标记登录的用户
                            recordEntity.UserCode = strUserName;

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
                                packetEntity.UserCode = strUserName;
                                packetEntity.ServerUpdateTime = GetUniqueServerUpdateTime();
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
                            recordEntity.ServerUpdateTime = GetUniqueServerUpdateTime();
                            recordEntity.SyncStatus = 1;
                            //标记登录的用户
                            recordEntity.UserCode = strUserName;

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
                                packetEntity.UserCode = strUserName;
                                packetEntity.ServerUpdateTime = GetUniqueServerUpdateTime();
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

            // 修改时间：2026-03-27  修改原因：移除无用的全量查询（existingRecords222），该查询加载所有巡检记录导致大数据量时严重性能劣化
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
                            recordEntity.ServerUpdateTime = GetUniqueServerUpdateTime();
                            recordEntity.SyncStatus = 1;
                            //标记登录的用户
                            recordEntity.UserCode = strUserName;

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
                                packetEntity.UserCode = strUserName;
                                packetEntity.ServerUpdateTime = GetUniqueServerUpdateTime();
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
                                    packetEntity.UserCode = strUserName;
                                    packetEntity.ServerUpdateTime = GetUniqueServerUpdateTime();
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
                SyncDownloadResponse<TDto> curResponse = new SyncDownloadResponse<TDto>()
                {
                    Success = false,
                    Message = "Not login"
                };
                return ReturnJson(curResponse);
            }
        }
        #endregion

        Expression<Func<TDto, bool>> exp = item => (!item.IsDeleted
            && item.UserCode == strUserCode
        );
        
        if (lastSyncTime != null && lastSyncTime.HasValue)
        {
            exp = exp.And(item => item.ServerUpdateTime > lastSyncTime.Value);
        }

        var vData = service.Query(exp, s => s.ServerUpdateTime)?
                 .Take(nMaxQty)?
                    .ToList();
        // 修改时间：2026-03-27  修改原因：修复HasMore始终为false导致分页下载不完整的问题，并补充LastRecordTime供客户端推进时间游标
        bool hasMore = vData != null && vData.Count >= nMaxQty;
        DateTime? lastRecordTime = (vData != null && vData.Count > 0) ? vData.Last().ServerUpdateTime : (DateTime?)null;
        SyncDownloadResponse<TDto> curResponseRet = new SyncDownloadResponse<TDto>()
        {
            Success = true,
            TotalCount = (vData==null)?0: vData.Count,
            Message = "No records found",
            Data = vData,
            HasMore = hasMore,
            LastRecordTime = lastRecordTime,
        };
        return ReturnJson(curResponseRet);
    }
    #endregion

    #region DownloadCollectionPackets
    [HttpPost]
    [Route("deletedRecords/download")]
    public HttpResponseMessage DownloadDeletedRecords([FromBody] SyncDownloadRequest request)
    {
        SyncDownloadResponse<int> curResponseRet = new SyncDownloadResponse<int>()
        {
            Success = true,
            TotalCount = 0,
            Message = "No records found",
            Data = new List<int>() { }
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