using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Linq.Expressions;
using System.Net;
using System.Net.Http;
using System.Web.Http;
using Newtonsoft.Json;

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

    #region 数据采集记录同步

    /// <summary>
    /// 获取需要同步的数据采集记录ID列表
    /// </summary>
    [HttpPost]
    [Route("collection/getIds")]
    public HttpResponseMessage GetCollectionRecordIds([FromBody] SyncRequest request)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Download", "DataCollectionRecord", request);

        try
        {
            // 预热查询
            _dataCollectionRecordService.Query(s => s.IsDeleted, o => o.Id);

            // 构建查询条件
            Expression<Func<DataCollectionRecordDto, bool>> whereExp = s => !s.IsDeleted;

            // 如果提供了最后同步时间,只获取之后更新的记录
            if (request.LastSyncTime.HasValue)
            {
                whereExp = s => !s.IsDeleted &&
                    (s.UpdateTime > request.LastSyncTime.Value ||
                     s.ServerUpdateTime > request.LastSyncTime.Value);
            }

            // 用户过滤
            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                whereExp = CombineExpressions(whereExp,
                    s => s.UserName == userName || string.IsNullOrEmpty(s.UserName));
            }

            var allRecords = _dataCollectionRecordService.Query(whereExp, o => o.CreateDateTime);
            var totalCount = allRecords.Count;

            var ids = allRecords
                .Skip(request.Page * request.PageSize)
                .Take(request.PageSize)
                .Select(s => s.UId)
                .ToList();

            stopwatch.Stop();
            syncLog.RecordCount = ids.Count;
            syncLog.Status = "Success";
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            syncLog.Details = JsonConvert.SerializeObject(new
            {
                TotalCount = totalCount,
                Page = request.Page,
                PageSize = request.PageSize
            });
            _syncLogService.Add(syncLog);

            return ReturnJson(new SyncResponse<string>
            {
                Success = true,
                Data = ids,
                TotalCount = totalCount,
                CurrentPage = request.Page,
                PageSize = request.PageSize,
                HasMore = (request.Page + 1) * request.PageSize < totalCount,
                ServerTime = DateTime.Now,
                Message = $"成功获取 {ids.Count} 条记录ID"
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 根据ID列表获取数据采集记录详情
    /// </summary>
    [HttpPost]
    [Route("collection/getByIds")]
    public HttpResponseMessage GetCollectionRecordsByIds([FromBody] List<string> ids)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Download", "DataCollectionRecord_Details", null);

        try
        {
            if (ids == null || !ids.Any())
            {
                return ReturnJson(new { success = false, message = "ID列表不能为空" });
            }

            var records = _dataCollectionRecordService.Query(
                s => ids.Contains(s.UId) && !s.IsDeleted,
                o => o.CreateDateTime);

            // 获取关联的数据包
            foreach (var record in records)
            {
                record.Packets = _dataCollectionPacketService.Query(
                    p => p.DataCollectionRecordUId == record.UId && !p.IsDeleted,
                    o => o.CreateDateTime);
            }

            stopwatch.Stop();
            syncLog.RecordCount = records.Count;
            syncLog.Status = "Success";
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            syncLog.Details = JsonConvert.SerializeObject(new
            {
                RequestedIds = ids.Count,
                ReturnedRecords = records.Count
            });
            _syncLogService.Add(syncLog);

            return ReturnJson(new
            {
                success = true,
                data = records,
                serverTime = DateTime.Now,
                message = $"成功获取 {records.Count} 条记录详情"
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 上传数据采集记录到服务器
    /// </summary>
    [HttpPost]
    [Route("collection/upload")]
    public HttpResponseMessage UploadCollectionRecords([FromBody] UploadRequest<DataCollectionRecordDto> request)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Upload", "DataCollectionRecord", request.SyncRequest);

        try
        {
            int newCount = 0;
            int updatedCount = 0;
            var errors = new List<string>();

            foreach (var record in request.Records)
            {
                try
                {
                    var existing = _dataCollectionRecordService.GetOne(s => s.UId == record.UId);

                    if (existing == null)
                    {
                        // 新记录
                        record.ServerUpdateTime = DateTime.Now;
                        record.SyncStatus = 1;
                        _dataCollectionRecordService.Add(record);
                        newCount++;
                    }
                    else
                    {
                        // 更新记录 - 客户端数据更新时才覆盖
                        if (record.UpdateTime > existing.UpdateTime)
                        {
                            existing.ShowName = record.ShowName;
                            existing.MtCode = record.MtCode;
                            existing.MtName = record.MtName;
                            existing.UniteCode = record.UniteCode;
                            existing.UniteName = record.UniteName;
                            existing.UserName = record.UserName;
                            existing.DataStatus = record.DataStatus;
                            existing.UpdateTime = DateTime.Now;
                            existing.ServerUpdateTime = DateTime.Now;
                            existing.SyncStatus = 1;

                            // 更新 packets
                            if (record.Packets != null && record.Packets.Any())
                            {
                                // 删除旧的 packets
                                var oldPackets = _dataCollectionPacketService.Query(
                                    p => p.DataCollectionRecordUId == record.UId,
                                    o => o.Id);

                                foreach (var packet in oldPackets)
                                {
                                    _dataCollectionPacketService.Delete(packet.Id);
                                }

                                // 添加新的 packets
                                foreach (var packet in record.Packets)
                                {
                                    packet.DataCollectionRecordUId = record.UId;
                                    _dataCollectionPacketService.Add(packet);
                                }
                            }

                            _dataCollectionRecordService.Update(existing);
                            updatedCount++;
                        }
                    }
                }
                catch (Exception ex)
                {
                    errors.Add($"记录 {record.UId}: {ex.Message}");
                }
            }

            stopwatch.Stop();
            syncLog.RecordCount = newCount + updatedCount;
            syncLog.Status = errors.Any() ? "Partial" : "Success";
            syncLog.ErrorMessage = errors.Any() ? string.Join("; ", errors) : null;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            syncLog.Details = JsonConvert.SerializeObject(new
            {
                NewCount = newCount,
                UpdatedCount = updatedCount,
                ErrorCount = errors.Count
            });
            _syncLogService.Add(syncLog);

            return ReturnJson(new
            {
                success = true,
                newCount,
                updatedCount,
                errorCount = errors.Count,
                errors,
                serverTime = DateTime.Now,
                message = $"成功同步 {newCount + updatedCount} 条记录"
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 获取已删除的记录ID列表
    /// </summary>
    [HttpPost]
    [Route("collection/getDeletedIds")]
    public HttpResponseMessage GetDeletedCollectionRecordIds([FromBody] SyncRequest request)
    {
        try
        {
            Expression<Func<DataCollectionRecordDto, bool>> whereExp = s => s.IsDeleted;

            if (request.LastSyncTime.HasValue)
            {
                whereExp = s => s.IsDeleted && s.UpdateTime > request.LastSyncTime.Value;
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                whereExp = CombineExpressions(whereExp, s => s.UserName == userName);
            }

            var deletedIds = _dataCollectionRecordService.Query(whereExp, o => o.UpdateTime)
                .Select(s => s.UId)
                .ToList();

            return ReturnJson(new
            {
                success = true,
                data = deletedIds,
                serverTime = DateTime.Now,
                message = $"获取到 {deletedIds.Count} 条已删除记录"
            });
        }
        catch (Exception ex)
        {
            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    #endregion

    #region 原始数据采集记录同步

    /// <summary>
    /// 获取需要同步的原始数据采集记录ID列表
    /// </summary>
    [HttpPost]
    [Route("rawCollection/getIds")]
    public HttpResponseMessage GetRawCollectionRecordIds([FromBody] SyncRequest request)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Download", "RawDataCollectionRecord", request);

        try
        {
            Expression<Func<RawDataCollectionRecordDto, bool>> whereExp = s => !s.IsDeleted;

            if (request.LastSyncTime.HasValue)
            {
                whereExp = s => !s.IsDeleted &&
                    (s.UpdateTime > request.LastSyncTime.Value ||
                     s.ServerUpdateTime > request.LastSyncTime.Value);
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                whereExp = CombineExpressions(whereExp,
                    s => s.UserName == userName || string.IsNullOrEmpty(s.UserName));
            }

            var allRecords = _rawDataCollectionRecordService.Query(whereExp, o => o.CreateDateTime);
            var totalCount = allRecords.Count;

            var ids = allRecords
                .Skip(request.Page * request.PageSize)
                .Take(request.PageSize)
                .Select(s => s.UId)
                .ToList();

            stopwatch.Stop();
            syncLog.RecordCount = ids.Count;
            syncLog.Status = "Success";
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            syncLog.Details = JsonConvert.SerializeObject(new
            {
                TotalCount = totalCount,
                Page = request.Page,
                PageSize = request.PageSize
            });
            _syncLogService.Add(syncLog);

            return ReturnJson(new SyncResponse<string>
            {
                Success = true,
                Data = ids,
                TotalCount = totalCount,
                CurrentPage = request.Page,
                PageSize = request.PageSize,
                HasMore = (request.Page + 1) * request.PageSize < totalCount,
                ServerTime = DateTime.Now,
                Message = $"成功获取 {ids.Count} 条记录ID"
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 根据ID列表获取原始数据采集记录详情
    /// </summary>
    [HttpPost]
    [Route("rawCollection/getByIds")]
    public HttpResponseMessage GetRawCollectionRecordsByIds([FromBody] List<string> ids)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Download", "RawDataCollectionRecord_Details", null);

        try
        {
            if (ids == null || !ids.Any())
            {
                return ReturnJson(new { success = false, message = "ID列表不能为空" });
            }

            var records = _rawDataCollectionRecordService.Query(
                s => ids.Contains(s.UId) && !s.IsDeleted,
                o => o.CreateDateTime);

            foreach (var record in records)
            {
                record.Packets = _rawDataCollectionPacketService.Query(
                    p => p.RawDataCollectionRecordUId == record.UId && !p.IsDeleted,
                    o => o.CreateDateTime);
            }

            stopwatch.Stop();
            syncLog.RecordCount = records.Count;
            syncLog.Status = "Success";
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new
            {
                success = true,
                data = records,
                serverTime = DateTime.Now,
                message = $"成功获取 {records.Count} 条记录详情"
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 上传原始数据采集记录到服务器
    /// </summary>
    [HttpPost]
    [Route("rawCollection/upload")]
    public HttpResponseMessage UploadRawCollectionRecords([FromBody] UploadRequest<RawDataCollectionRecordDto> request)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Upload", "RawDataCollectionRecord", request.SyncRequest);

        try
        {
            int newCount = 0;
            int updatedCount = 0;
            var errors = new List<string>();

            foreach (var record in request.Records)
            {
                try
                {
                    var existing = _rawDataCollectionRecordService.GetOne(s => s.UId == record.UId);

                    if (existing == null)
                    {
                        record.ServerUpdateTime = DateTime.Now;
                        record.SyncStatus = 1;
                        _rawDataCollectionRecordService.Add(record);
                        newCount++;
                    }
                    else
                    {
                        if (record.UpdateTime > existing.UpdateTime)
                        {
                            existing.ShowName = record.ShowName;
                            existing.UserName = record.UserName;
                            existing.DataStatus = record.DataStatus;
                            existing.UpdateTime = DateTime.Now;
                            existing.ServerUpdateTime = DateTime.Now;
                            existing.SyncStatus = 1;

                            if (record.Packets != null && record.Packets.Any())
                            {
                                var oldPackets = _rawDataCollectionPacketService.Query(
                                    p => p.RawDataCollectionRecordUId == record.UId,
                                    o => o.Id);

                                foreach (var packet in oldPackets)
                                {
                                    _rawDataCollectionPacketService.Delete(packet.Id);
                                }

                                foreach (var packet in record.Packets)
                                {
                                    packet.RawDataCollectionRecordUId = record.UId;
                                    _rawDataCollectionPacketService.Add(packet);
                                }
                            }

                            _rawDataCollectionRecordService.Update(existing);
                            updatedCount++;
                        }
                    }
                }
                catch (Exception ex)
                {
                    errors.Add($"记录 {record.UId}: {ex.Message}");
                }
            }

            stopwatch.Stop();
            syncLog.RecordCount = newCount + updatedCount;
            syncLog.Status = errors.Any() ? "Partial" : "Success";
            syncLog.ErrorMessage = errors.Any() ? string.Join("; ", errors) : null;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new
            {
                success = true,
                newCount,
                updatedCount,
                errorCount = errors.Count,
                errors,
                serverTime = DateTime.Now,
                message = $"成功同步 {newCount + updatedCount} 条记录"
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 获取已删除的原始数据采集记录ID列表
    /// </summary>
    [HttpPost]
    [Route("rawCollection/getDeletedIds")]
    public HttpResponseMessage GetDeletedRawCollectionRecordIds([FromBody] SyncRequest request)
    {
        try
        {
            Expression<Func<RawDataCollectionRecordDto, bool>> whereExp = s => s.IsDeleted;

            if (request.LastSyncTime.HasValue)
            {
                whereExp = s => s.IsDeleted && s.UpdateTime > request.LastSyncTime.Value;
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                whereExp = CombineExpressions(whereExp, s => s.UserName == userName);
            }

            var deletedIds = _rawDataCollectionRecordService.Query(whereExp, o => o.UpdateTime)
                .Select(s => s.UId)
                .ToList();

            return ReturnJson(new
            {
                success = true,
                data = deletedIds,
                serverTime = DateTime.Now,
                message = $"获取到 {deletedIds.Count} 条已删除记录"
            });
        }
        catch (Exception ex)
        {
            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    #endregion

    #region 巡检记录同步

    /// <summary>
    /// 获取需要同步的巡检记录ID列表
    /// </summary>
    [HttpPost]
    [Route("inspection/getIds")]
    public HttpResponseMessage GetInspectionRecordIds([FromBody] SyncRequest request)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Download", "DataInspectionRecord", request);

        try
        {
            Expression<Func<DataInspectionRecordDto, bool>> whereExp =
                s => !s.IsDeleted && s.DataStatus == 1;

            if (request.LastSyncTime.HasValue)
            {
                whereExp = s => !s.IsDeleted && s.DataStatus == 1 &&
                    (s.UpdateTime > request.LastSyncTime.Value ||
                     s.ServerUpdateTime > request.LastSyncTime.Value);
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                whereExp = CombineExpressions(whereExp,
                    s => s.UserName == userName || string.IsNullOrEmpty(s.UserName));
            }

            var allRecords = _dataInspectionRecordService.Query(whereExp, o => o.InspectionTime);
            var totalCount = allRecords.Count;

            var ids = allRecords
                .Skip(request.Page * request.PageSize)
                .Take(request.PageSize)
                .Select(s => s.UId)
                .ToList();

            stopwatch.Stop();
            syncLog.RecordCount = ids.Count;
            syncLog.Status = "Success";
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new SyncResponse<string>
            {
                Success = true,
                Data = ids,
                TotalCount = totalCount,
                CurrentPage = request.Page,
                PageSize = request.PageSize,
                HasMore = (request.Page + 1) * request.PageSize < totalCount,
                ServerTime = DateTime.Now
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 根据ID列表获取巡检记录详情
    /// </summary>
    [HttpPost]
    [Route("inspection/getByIds")]
    public HttpResponseMessage GetInspectionRecordsByIds([FromBody] List<string> ids)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Download", "DataInspectionRecord_Details", null);

        try
        {
            if (ids == null || !ids.Any())
            {
                return ReturnJson(new { success = false, message = "ID列表不能为空" });
            }

            var records = _dataInspectionRecordService.Query(
                s => ids.Contains(s.UId) && !s.IsDeleted,
                o => o.CreateDateTime);

            foreach (var record in records)
            {
                record.Points = _dataInspectionPointService.Query(
                    p => p.DataInspectionRecordUId == record.UId && !p.IsDeleted,
                    o => o.PointOrder);

                foreach (var point in record.Points)
                {
                    point.Packets = _dataInspectionPacketService.Query(
                        pk => pk.DataInspectionPointUId == point.UId && !pk.IsDeleted,
                        o => o.CreateDateTime);
                }
            }

            stopwatch.Stop();
            syncLog.RecordCount = records.Count;
            syncLog.Status = "Success";
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new
            {
                success = true,
                data = records,
                serverTime = DateTime.Now
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 上传巡检记录到服务器
    /// </summary>
    [HttpPost]
    [Route("inspection/upload")]
    public HttpResponseMessage UploadInspectionRecords([FromBody] UploadRequest<DataInspectionRecordDto> request)
    {
        var stopwatch = Stopwatch.StartNew();
        var syncLog = CreateSyncLog("Upload", "DataInspectionRecord", request.SyncRequest);

        try
        {
            int newCount = 0;
            int updatedCount = 0;
            var errors = new List<string>();

            foreach (var record in request.Records)
            {
                try
                {
                    var existing = _dataInspectionRecordService.GetOne(s => s.UId == record.UId);

                    if (existing == null)
                    {
                        record.ServerUpdateTime = DateTime.Now;
                        record.SyncStatus = 1;
                        _dataInspectionRecordService.Add(record);
                        newCount++;
                    }
                    else
                    {
                        if (record.UpdateTime > existing.UpdateTime)
                        {
                            existing.InspectionName = record.InspectionName;
                            existing.InspectionPerson = record.InspectionPerson;
                            existing.InspectionTime = record.InspectionTime;
                            existing.Location = record.Location;
                            existing.InspectionMark = record.InspectionMark;
                            existing.Photo = record.Photo;
                            existing.DataStatus = record.DataStatus;
                            existing.UpdateTime = DateTime.Now;
                            existing.ServerUpdateTime = DateTime.Now;
                            existing.SyncStatus = 1;

                            if (record.Points != null && record.Points.Any())
                            {
                                var oldPoints = _dataInspectionPointService.Query(
                                    p => p.DataInspectionRecordUId == record.UId,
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

                                foreach (var point in record.Points)
                                {
                                    point.DataInspectionRecordUId = record.UId;
                                    _dataInspectionPointService.Add(point);

                                    if (point.Packets != null)
                                    {
                                        foreach (var packet in point.Packets)
                                        {
                                            packet.DataInspectionPointUId = point.UId;
                                            _dataInspectionPacketService.Add(packet);
                                        }
                                    }
                                }
                            }

                            _dataInspectionRecordService.Update(existing);
                            updatedCount++;
                        }
                    }
                }
                catch (Exception ex)
                {
                    errors.Add($"记录 {record.UId}: {ex.Message}");
                }
            }

            stopwatch.Stop();
            syncLog.RecordCount = newCount + updatedCount;
            syncLog.Status = errors.Any() ? "Partial" : "Success";
            syncLog.ErrorMessage = errors.Any() ? string.Join("; ", errors) : null;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog);

            return ReturnJson(new
            {
                success = true,
                newCount,
                updatedCount,
                errorCount = errors.Count,
                errors,
                serverTime = DateTime.Now
            });
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            syncLog.Status = "Failed";
            syncLog.ErrorMessage = ex.Message;
            syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
            _syncLogService.Add(syncLog