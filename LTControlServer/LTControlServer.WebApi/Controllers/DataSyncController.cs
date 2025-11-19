using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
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
                var lastSyncTime = request.LastSyncTime.Value;
                whereExp = s => !s.IsDeleted &&
                    (s.UpdateTime > lastSyncTime || s.ServerUpdateTime > lastSyncTime);
            }

            // 用户过滤
            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) &&
                    (s.UserName == userName || string.IsNullOrEmpty(s.UserName));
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
                var lastSyncTime = request.LastSyncTime.Value;
                whereExp = s => s.IsDeleted && s.UpdateTime > lastSyncTime;
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && s.UserName == userName;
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
            // 预热查询
            _rawDataCollectionRecordService.Query(s => s.IsDeleted, o => o.Id);

            Expression<Func<RawDataCollectionRecordDto, bool>> whereExp = s => !s.IsDeleted;

            if (request.LastSyncTime.HasValue)
            {
                var lastSyncTime = request.LastSyncTime.Value;
                whereExp = s => !s.IsDeleted &&
                    (s.UpdateTime > lastSyncTime || s.ServerUpdateTime > lastSyncTime);
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) &&
                    (s.UserName == userName || string.IsNullOrEmpty(s.UserName));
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
                var lastSyncTime = request.LastSyncTime.Value;
                whereExp = s => s.IsDeleted && s.UpdateTime > lastSyncTime;
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && s.UserName == userName;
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
            // 预热查询
            _dataInspectionRecordService.Query(s => s.IsDeleted, o => o.Id);

            Expression<Func<DataInspectionRecordDto, bool>> whereExp =
                s => !s.IsDeleted && s.DataStatus == 1;

            if (request.LastSyncTime.HasValue)
            {
                var lastSyncTime = request.LastSyncTime.Value;
                whereExp = s => !s.IsDeleted && s.DataStatus == 1 &&
                    (s.UpdateTime > lastSyncTime || s.ServerUpdateTime > lastSyncTime);
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) &&
                    (s.UserName == userName || string.IsNullOrEmpty(s.UserName));
            }

            var allRecords = _dataInspectionRecordService.Query(whereExp, o => o.InspectionTime ?? o.CreateDateTime);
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
    /// 获取已删除的巡检记录ID列表
    /// </summary>
    [HttpPost]
    [Route("inspection/getDeletedIds")]
    public HttpResponseMessage GetDeletedInspectionRecordIds([FromBody] SyncRequest request)
    {
        try
        {
            Expression<Func<DataInspectionRecordDto, bool>> whereExp = s => s.IsDeleted;

            if (request.LastSyncTime.HasValue)
            {
                var lastSyncTime = request.LastSyncTime.Value;
                whereExp = s => s.IsDeleted && s.UpdateTime > lastSyncTime;
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && s.UserName == userName;
            }

            var deletedIds = _dataInspectionRecordService.Query(whereExp, o => o.UpdateTime ?? o.CreateDateTime)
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

    #region 同步日志查询

    /// <summary>
    /// 获取同步日志列表
    /// </summary>
    [HttpPost]
    [Route("logs/query")]
    public HttpResponseMessage QuerySyncLogs([FromBody] SyncLogQueryRequest request)
    {
        try
        {
            Expression<Func<SyncLogDto, bool>> whereExp = s => !s.IsDeleted;

            if (request.StartTime.HasValue)
            {
                var startTime = request.StartTime.Value;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && s.SyncTime >= startTime;
            }

            if (request.EndTime.HasValue)
            {
                var endTime = request.EndTime.Value;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && s.SyncTime <= endTime;
            }

            if (!string.IsNullOrEmpty(request.SyncType))
            {
                var syncType = request.SyncType;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && s.SyncType == syncType;
            }

            if (!string.IsNullOrEmpty(request.TableName))
            {
                var tableName = request.TableName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && s.TableName == tableName;
            }

            if (!string.IsNullOrEmpty(request.UserName))
            {
                var userName = request.UserName;
                var currentExp = whereExp;
                whereExp = s => currentExp.Compile()(s) && s.UserName == userName;
            }

            var allLogs = _syncLogService.Query(whereExp, o => o.SyncTime, false);
            var totalCount = allLogs.Count;

            var logs = allLogs
                .Skip(request.Page * request.PageSize)
                .Take(request.PageSize)
                .ToList();

            return ReturnJson(new
            {
                success = true,
                data = logs,
                totalCount,
                page = request.Page,
                pageSize = request.PageSize,
                message = $"成功获取 {logs.Count} 条同步日志"
            });
        }
        catch (Exception ex)
        {
            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 获取同步统计信息
    /// </summary>
    [HttpGet]
    [Route("summary")]
    public HttpResponseMessage GetSyncSummary(string userName = null)
    {
        try
        {
            var summaries = new List<SyncSummary>();

            // 数据采集记录统计
            var collectionSummary = GetCollectionRecordSummary(userName);
            summaries.Add(collectionSummary);

            // 原始数据采集记录统计
            var rawCollectionSummary = GetRawCollectionRecordSummary(userName);
            summaries.Add(rawCollectionSummary);

            // 巡检记录统计
            var inspectionSummary = GetInspectionRecordSummary(userName);
            summaries.Add(inspectionSummary);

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
    /// 获取同步状态统计（按表分类）
    /// </summary>
    [HttpGet]
    [Route("status")]
    public HttpResponseMessage GetSyncStatus(string userName = null)
    {
        try
        {
            var result = new
            {
                collection = GetCollectionSyncStatus(userName),
                rawCollection = GetRawCollectionSyncStatus(userName),
                inspection = GetInspectionSyncStatus(userName),
                serverTime = DateTime.Now
            };

            return ReturnJson(new
            {
                success = true,
                data = result,
                message = "成功获取同步状态"
            });
        }
        catch (Exception ex)
        {
            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 清理旧的同步日志
    /// </summary>
    [HttpPost]
    [Route("logs/cleanup")]
    public HttpResponseMessage CleanupOldLogs([FromBody] CleanupRequest request)
    {
        try
        {
            if (request == null || !request.BeforeDate.HasValue)
            {
                return ReturnJson(new { success = false, message = "请提供清理日期" });
            }

            var beforeDate = request.BeforeDate.Value;
            var deletedCount = _syncLogService.GetCount(s => s.SyncTime < beforeDate);

            var deleteResult = _syncLogService.DeleteBySetTag(s => s.SyncTime < beforeDate);

            return ReturnJson(new
            {
                success = deleteResult,
                deletedCount,
                serverTime = DateTime.Now,
                message = deleteResult ? $"成功清理 {deletedCount} 条日志" : "清理失败"
            });
        }
        catch (Exception ex)
        {
            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    #endregion

    #region 批量操作

    /// <summary>
    /// 批量更新同步状态
    /// </summary>
    [HttpPost]
    [Route("collection/batchUpdateStatus")]
    public HttpResponseMessage BatchUpdateCollectionSyncStatus([FromBody] BatchUpdateStatusRequest request)
    {
        try
        {
            if (request == null || request.UIds == null || !request.UIds.Any())
            {
                return ReturnJson(new { success = false, message = "UId列表不能为空" });
            }

            int updatedCount = 0;
            foreach (var uid in request.UIds)
            {
                var record = _dataCollectionRecordService.GetOne(s => s.UId == uid);
                if (record != null)
                {
                    record.SyncStatus = request.SyncStatus;
                    record.ServerUpdateTime = DateTime.Now;
                    _dataCollectionRecordService.Update(record);
                    updatedCount++;
                }
            }

            return ReturnJson(new
            {
                success = true,
                updatedCount,
                serverTime = DateTime.Now,
                message = $"成功更新 {updatedCount} 条记录的同步状态"
            });
        }
        catch (Exception ex)
        {
            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    /// <summary>
    /// 批量删除数据采集记录
    /// </summary>
    [HttpPost]
    [Route("collection/batchDelete")]
    public HttpResponseMessage BatchDeleteCollectionRecords([FromBody] List<string> uIds)
    {
        try
        {
            if (uIds == null || !uIds.Any())
            {
                return ReturnJson(new { success = false, message = "UId列表不能为空" });
            }

            int deletedCount = 0;
            foreach (var uid in uIds)
            {
                var result = _dataCollectionRecordService.DeleteBySetTag(s => s.UId == uid);
                if (result)
                {
                    deletedCount++;
                }
            }

            return ReturnJson(new
            {
                success = true,
                deletedCount,
                serverTime = DateTime.Now,
                message = $"成功删除 {deletedCount} 条记录"
            });
        }
        catch (Exception ex)
        {
            return ReturnJson(new { success = false, message = ex.Message });
        }
    }

    #endregion

    #region 辅助方法

    /// <summary>
    /// 创建同步日志
    /// </summary>
    private SyncLogDto CreateSyncLog(string syncType, string tableName, SyncRequest request)
    {
        return new SyncLogDto
        {
            UId = Guid.NewGuid().ToString("N"),
            SyncTime = DateTime.Now,
            SyncType = syncType,
            TableName = tableName,
            UserName = request?.UserName ?? string.Empty,
            DeviceId = request?.DeviceId ?? string.Empty
        };
    }

    /// <summary>
    /// 获取数据采集记录同步摘要
    /// </summary>
    private SyncSummary GetCollectionRecordSummary(string userName)
    {
        try
        {
            Expression<Func<DataCollectionRecordDto, bool>> whereExp = s => !s.IsDeleted;

            if (!string.IsNullOrEmpty(userName))
            {
                var uName = userName;
                whereExp = s => !s.IsDeleted &&
                    (s.UserName == uName || string.IsNullOrEmpty(s.UserName));
            }

            var allRecords = _dataCollectionRecordService.Query(whereExp, o => o.Id);
            var totalCount = allRecords.Count;
            var syncedCount = allRecords.Count(r => r.SyncStatus == 1);
            var unsyncedCount = totalCount - syncedCount;

            Expression<Func<DataCollectionRecordDto, bool>> deletedExp = s => s.IsDeleted;
            if (!string.IsNullOrEmpty(userName))
            {
                var uName = userName;
                deletedExp = s => s.IsDeleted && s.UserName == uName;
            }
            var deletedCount = _dataCollectionRecordService.GetCount(deletedExp);

            var lastSyncLog = _syncLogService.Query(
                s => s.TableName == "DataCollectionRecord" && s.Status == "Success",
                o => o.SyncTime,
                false).FirstOrDefault();

            return new SyncSummary
            {
                TableName = "DataCollectionRecord",
                TotalCount = totalCount,
                NewCount = unsyncedCount,
                UpdatedCount = syncedCount,
                DeletedCount = deletedCount,
                LastSyncTime = lastSyncLog?.SyncTime
            };
        }
        catch (Exception)
        {
            return new SyncSummary
            {
                TableName = "DataCollectionRecord",
                TotalCount = 0,
                NewCount = 0,
                UpdatedCount = 0,
                DeletedCount = 0,
                LastSyncTime = null
            };
        }
    }

    /// <summary>
    /// 获取原始数据采集记录同步摘要
    /// </summary>
    private SyncSummary GetRawCollectionRecordSummary(string userName)
    {
        try
        {
            Expression<Func<RawDataCollectionRecordDto, bool>> whereExp = s => !s.IsDeleted;

            if (!string.IsNullOrEmpty(userName))
            {
                var uName = userName;
                whereExp = s => !s.IsDeleted &&
                    (s.UserName == uName || string.IsNullOrEmpty(s.UserName));
            }

            var allRecords = _rawDataCollectionRecordService.Query(whereExp, o => o.Id);
            var totalCount = allRecords.Count;
            var syncedCount = allRecords.Count(r => r.SyncStatus == 1);
            var unsyncedCount = totalCount - syncedCount;

            Expression<Func<RawDataCollectionRecordDto, bool>> deletedExp = s => s.IsDeleted;
            if (!string.IsNullOrEmpty(userName))
            {
                var uName = userName;
                deletedExp = s => s.IsDeleted && s.UserName == uName;
            }
            var deletedCount = _rawDataCollectionRecordService.GetCount(deletedExp);

            var lastSyncLog = _syncLogService.Query(
                s => s.TableName == "RawDataCollectionRecord" && s.Status == "Success",
                o => o.SyncTime,
                false).FirstOrDefault();

            return new SyncSummary
            {
                TableName = "RawDataCollectionRecord",
                TotalCount = totalCount,
                NewCount = unsyncedCount,
                UpdatedCount = syncedCount,
                DeletedCount = deletedCount,
                LastSyncTime = lastSyncLog?.SyncTime
            };
        }
        catch (Exception)
        {
            return new SyncSummary
            {
                TableName = "RawDataCollectionRecord",
                TotalCount = 0,
                NewCount = 0,
                UpdatedCount = 0,
                DeletedCount = 0,
                LastSyncTime = null
            };
        }
    }

    /// <summary>
    /// 获取巡检记录同步摘要
    /// </summary>
    private SyncSummary GetInspectionRecordSummary(string userName)
    {
        try
        {
            Expression<Func<DataInspectionRecordDto, bool>> whereExp = s => !s.IsDeleted;

            if (!string.IsNullOrEmpty(userName))
            {
                var uName = userName;
                whereExp = s => !s.IsDeleted &&
                    (s.UserName == uName || string.IsNullOrEmpty(s.UserName));
            }

            var allRecords = _dataInspectionRecordService.Query(whereExp, o => o.Id);
            var totalCount = allRecords.Count;
            var syncedCount = allRecords.Count(r => r.SyncStatus == 1);
            var unsyncedCount = totalCount - syncedCount;

            Expression<Func<DataInspectionRecordDto, bool>> deletedExp = s => s.IsDeleted;
            if (!string.IsNullOrEmpty(userName))
            {
                var uName = userName;
                deletedExp = s => s.IsDeleted && s.UserName == uName;
            }
            var deletedCount = _dataInspectionRecordService.GetCount(deletedExp);

            var lastSyncLog = _syncLogService.Query(
                s => s.TableName == "DataInspectionRecord" && s.Status == "Success",
                o => o.SyncTime,
                false).FirstOrDefault();

            return new SyncSummary
            {
                TableName = "DataInspectionRecord",
                TotalCount = totalCount,
                NewCount = unsyncedCount,
                UpdatedCount = syncedCount,
                DeletedCount = deletedCount,
                LastSyncTime = lastSyncLog?.SyncTime
            };
        }
        catch (Exception)
        {
            return new SyncSummary
            {
                TableName = "DataInspectionRecord",
                TotalCount = 0,
                NewCount = 0,
                UpdatedCount = 0,
                DeletedCount = 0,
                LastSyncTime = null
            };
        }
    }

    /// <summary>
    /// 获取数据采集记录同步状态
    /// </summary>
    private object GetCollectionSyncStatus(string userName)
    {
        Expression<Func<DataCollectionRecordDto, bool>> whereExp = s => !s.IsDeleted;
        if (!string.IsNullOrEmpty(userName))
        {
            var uName = userName;
            whereExp = s => !s.IsDeleted &&
                (s.UserName == uName || string.IsNullOrEmpty(s.UserName));
        }

        var records = _dataCollectionRecordService.Query(whereExp, o => o.Id);

        return new
        {
            total = records.Count,
            synced = records.Count(r => r.SyncStatus == 1),
            unsynced = records.Count(r => r.SyncStatus == 0),
            pending = records.Count(r => r.DataStatus == 0),
            completed = records.Count(r => r.DataStatus == 1)
        };
    }

    /// <summary>
    /// 获取原始数据采集记录同步状态
    /// </summary>
    private object GetRawCollectionSyncStatus(string userName)
    {
        Expression<Func<RawDataCollectionRecordDto, bool>> whereExp = s => !s.IsDeleted;
        if (!string.IsNullOrEmpty(userName))
        {
            var uName = userName;
            whereExp = s => !s.IsDeleted &&
                (s.UserName == uName || string.IsNullOrEmpty(s.UserName));
        }

        var records = _rawDataCollectionRecordService.Query(whereExp, o => o.Id);

        return new
        {
            total = records.Count,
            synced = records.Count(r => r.SyncStatus == 1),
            unsynced = records.Count(r => r.SyncStatus == 0),
            pending = records.Count(r => r.DataStatus == 0),
            completed = records.Count(r => r.DataStatus == 1)
        };
    }

    /// <summary>
    /// 获取巡检记录同步状态
    /// </summary>
    private object GetInspectionSyncStatus(string userName)
    {
        Expression<Func<DataInspectionRecordDto, bool>> whereExp = s => !s.IsDeleted;
        if (!string.IsNullOrEmpty(userName))
        {
            var uName = userName;
            whereExp = s => !s.IsDeleted &&
                (s.UserName == uName || string.IsNullOrEmpty(s.UserName));
        }

        var records = _dataInspectionRecordService.Query(whereExp, o => o.Id);

        return new
        {
            total = records.Count,
            synced = records.Count(r => r.SyncStatus == 1),
            unsynced = records.Count(r => r.SyncStatus == 0),
            pending = records.Count(r => r.DataStatus == 0),
            completed = records.Count(r => r.DataStatus == 1)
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