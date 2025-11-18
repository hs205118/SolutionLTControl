using LTControlServer.Entity;
using LTControlServer.Service.Abstracts;
using LTControlServer.WebApi.Models;
using LTControlServer.WebApi.Models.DataSync;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Data.Entity;
using System.Diagnostics;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Claims;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 数据同步控制器 - 负责客户端与服务端的数据双向同步
    /// </summary>
    [Authorize]
    [RoutePrefix("api/dataSync")]
    public class DataSyncController : ApiController
    {
        private readonly IDataCollectionService _collectionService;
        private readonly IRawDataCollectionService _rawCollectionService;
        private readonly IDataInspectionService _inspectionService;
        private readonly ISyncLogService _syncLogService;

        public DataSyncController(
            IDataCollectionService collectionService,
            IRawDataCollectionService rawCollectionService,
            IDataInspectionService inspectionService,
            ISyncLogService syncLogService)
        {
            _collectionService = collectionService;
            _rawCollectionService = rawCollectionService;
            _inspectionService = inspectionService;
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
                var query = _collectionService.Query(s => !s.IsDeleted);

                // 如果提供了最后同步时间,只获取之后更新的记录
                if (request.LastSyncTime.HasValue)
                {
                    query = query.Where(s => s.UpdateTime > request.LastSyncTime.Value ||
                                            s.ServerUpdateTime > request.LastSyncTime.Value);
                }

                // 用户过滤
                if (!string.IsNullOrEmpty(request.UserName))
                {
                    query = query.Where(s => s.UserName == request.UserName ||
                                            string.IsNullOrEmpty(s.UserName));
                }

                var totalCount = query.Count();
                var ids = query.OrderBy(s => s.CreateTime)
                              .Skip(request.Page * request.PageSize)
                              .Take(request.PageSize)
                              .Select(s => s.Uid)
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

                var records = _collectionService.Query(s => ids.Contains(s.Uid) && !s.IsDeleted)
                    .Include(s => s.Packets)
                    .ToList();

                stopwatch.Stop();
                syncLog.RecordCount = records.Count;
                syncLog.Status = "Success";
                syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
                syncLog.Details = JsonConvert.SerializeObject(new { RequestedIds = ids.Count, ReturnedRecords = records.Count });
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
        public HttpResponseMessage UploadCollectionRecords([FromBody] UploadRequest<DataCollectionRecord> request)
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
                        var existing = _collectionService.Query(s => s.Uid == record.Uid).FirstOrDefault();

                        if (existing == null)
                        {
                            // 新记录
                            record.ServerUpdateTime = DateTime.Now;
                            record.SyncStatus = 1;
                            _collectionService.Add(record);
                            newCount++;
                        }
                        else
                        {
                            // 更新记录 - 服务器数据优先,但保留客户端的新数据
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
                                    var oldPackets = _collectionService.GetPacketsByRecordId(record.Uid);
                                    foreach (var packet in oldPackets)
                                    {
                                        _collectionService.DeletePacket(packet.Uid);
                                    }

                                    // 添加新的 packets
                                    foreach (var packet in record.Packets)
                                    {
                                        _collectionService.AddPacket(packet);
                                    }
                                }

                                _collectionService.Update(existing);
                                updatedCount++;
                            }
                        }
                    }
                    catch (Exception ex)
                    {
                        errors.Add($"记录 {record.Uid}: {ex.Message}");
                    }
                }

                _collectionService.SaveChanges();

                stopwatch.Stop();
                syncLog.RecordCount = newCount + updatedCount;
                syncLog.Status = errors.Any() ? "Partial" : "Success";
                syncLog.ErrorMessage = errors.Any() ? string.Join("; ", errors) : null;
                syncLog.DurationMs = stopwatch.ElapsedMilliseconds;
                syncLog.Details = JsonConvert.SerializeObject(new { NewCount = newCount, UpdatedCount = updatedCount, ErrorCount = errors.Count });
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
                var query = _collectionService.Query(s => s.IsDeleted);

                if (request.LastSyncTime.HasValue)
                {
                    query = query.Where(s => s.UpdateTime > request.LastSyncTime.Value);
                }

                if (!string.IsNullOrEmpty(request.UserName))
                {
                    query = query.Where(s => s.UserName == request.UserName);
                }

                var deletedIds = query.Select(s => s.Uid).ToList();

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

        [HttpPost]
        [Route("rawCollection/getIds")]
        public HttpResponseMessage GetRawCollectionRecordIds([FromBody] SyncRequest request)
        {
            // 实现与 GetCollectionRecordIds 类似
            // ...
        }

        [HttpPost]
        [Route("rawCollection/getByIds")]
        public HttpResponseMessage GetRawCollectionRecordsByIds([FromBody] List<string> ids)
        {
            // 实现与 GetCollectionRecordsByIds 类似
            // ...
        }

        [HttpPost]
        [Route("rawCollection/upload")]
        public HttpResponseMessage UploadRawCollectionRecords([FromBody] UploadRequest<RawDataCollectionRecord> request)
        {
            // 实现与 UploadCollectionRecords 类似
            // ...
        }

        #endregion

        #region 巡检记录同步

        [HttpPost]
        [Route("inspection/getIds")]
        public HttpResponseMessage GetInspectionRecordIds([FromBody] SyncRequest request)
        {
            var stopwatch = Stopwatch.StartNew();
            var syncLog = CreateSyncLog("Download", "DataInspectionRecord", request);

            try
            {
                var query = _inspectionService.Query(s => !s.IsDeleted && s.DataStatus == 1);

                if (request.LastSyncTime.HasValue)
                {
                    query = query.Where(s => s.UpdateTime > request.LastSyncTime.Value ||
                                            s.ServerUpdateTime > request.LastSyncTime.Value);
                }

                if (!string.IsNullOrEmpty(request.UserName))
                {
                    query = query.Where(s => s.UserName == request.UserName ||
                                            string.IsNullOrEmpty(s.UserName));
                }

                var totalCount = query.Count();
                var ids = query.OrderBy(s => s.InspectionTime)
                              .Skip(request.Page * request.PageSize)
                              .Take(request.PageSize)
                              .Select(s => s.Uid)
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

                var records = _inspectionService.Query(s => ids.Contains(s.Uid) && !s.IsDeleted)
                    .Include(s => s.Points)
                    .Include(s => s.Points.Select(p => p.Packets))
                    .ToList();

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

        [HttpPost]
        [Route("inspection/upload")]
        public HttpResponseMessage UploadInspectionRecords([FromBody] UploadRequest<DataInspectionRecord> request)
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
                        var existing = _inspectionService.Query(s => s.Uid == record.Uid).FirstOrDefault();

                        if (existing == null)
                        {
                            record.ServerUpdateTime = DateTime.Now;
                            record.SyncStatus = 1;
                            _inspectionService.Add(record);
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

                                // 更新测试点和数据包
                                if (record.Points != null && record.Points.Any())
                                {
                                    var oldPoints = _inspectionService.GetPointsByRecordId(record.Uid);
                                    foreach (var point in oldPoints)
                                    {
                                        var oldPackets = _inspectionService.GetPacketsByPointId(point.Uid);
                                        foreach (var packet in oldPackets)
                                        {
                                            _inspectionService.DeletePacket(packet.Uid);
                                        }
                                        _inspectionService.DeletePoint(point.Uid);
                                    }

                                    foreach (var point in record.Points)
                                    {
                                        _inspectionService.AddPoint(point);
                                        if (point.Packets != null)
                                        {
                                            foreach (var packet in point.Packets)
                                            {
                                                _inspectionService.AddPacket(packet);
                                            }
                                        }
                                    }
                                }

                                _inspectionService.Update(existing);
                                updatedCount++;
                            }
                        }
                    }
                    catch (Exception ex)
                    {
                        errors.Add($"记录 {record.Uid}: {ex.Message}");
                    }
                }

                _inspectionService.SaveChanges();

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
                _syncLogService.Add(syncLog);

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
                var query = _syncLogService.Query(s => true);

                if (request.StartTime.HasValue)
                {
                    query = query.Where(s => s.SyncTime >= request.StartTime.Value);
                }

                if (request.EndTime.HasValue)
                {
                    query = query.Where(s => s.SyncTime <= request.EndTime.Value);
                }

                if (!string.IsNullOrEmpty(request.SyncType))
                {
                    query = query.Where(s => s.SyncType == request.SyncType);
                }

                if (!string.IsNullOrEmpty(request.TableName))
                {
                    query = query.Where(s => s.TableName == request.TableName);
                }

                if (!string.IsNullOrEmpty(request.UserName))
                {
                    query = query.Where(s => s.UserName == request.UserName);
                }

                var totalCount = query.Count();
                var logs = query.OrderByDescending(s => s.SyncTime)
                               .Skip(request.Page * request.PageSize)
                               .Take(request.PageSize)
                               .ToList();

                return ReturnJson(new
                {
                    success = true,
                    data = logs,
                    totalCount,
                    page = request.Page,
                    pageSize = request.PageSize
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
                var collectionSummary = GetTableSyncSummary("DataCollectionRecord", userName, _collectionService);
                summaries.Add(collectionSummary);

                // 原始数据采集记录统计
                var rawCollectionSummary = GetTableSyncSummary("RawDataCollectionRecord", userName, _rawCollectionService);
                summaries.Add(rawCollectionSummary);

                // 巡检记录统计
                var inspectionSummary = GetTableSyncSummary("DataInspectionRecord", userName, _inspectionService);
                summaries.Add(inspectionSummary);

                return ReturnJson(new
                {
                    success = true,
                    data = summaries,
                    serverTime = DateTime.Now
                });
            }
            catch (Exception ex)
            {
                return ReturnJson(new { success = false, message = ex.Message });
            }
        }

        #endregion

        #region 辅助方法

        private SyncLog CreateSyncLog(string syncType, string tableName, SyncRequest request)
        {
            return new SyncLog
            {
                Uid = Guid.NewGuid().ToString(),
                SyncTime = DateTime.Now,
                SyncType = syncType,
                TableName = tableName,
                UserName = request?.UserName,
                DeviceId = request?.DeviceId
            };
        }

        private SyncSummary GetTableSyncSummary(string tableName, string userName, dynamic service)
        {
            var query = service.Query(s => true);

            if (!string.IsNullOrEmpty(userName))
            {
                query = query.Where(s => s.UserName == userName || string.IsNullOrEmpty(s.UserName));
            }

            var totalCount = query.Count();
            var syncedCount = query.Where(s => s.SyncStatus == 1).Count();
            var unsyncedCount = totalCount - syncedCount;

            var lastSyncLog = _syncLogService.Query(s => s.TableName == tableName && s.Status == "Success")
                                             .OrderByDescending(s => s.SyncTime)
                                             .FirstOrDefault();

            return new SyncSummary
            {
                TableName = tableName,
                TotalCount = totalCount,
                NewCount = unsyncedCount,
                UpdatedCount = syncedCount,
                DeletedCount = query.Where(s => s.IsDeleted).Count(),
                LastSyncTime = lastSyncLog?.SyncTime
            };
        }

        private HttpResponseMessage ReturnJson(object data)
        {
            return Request.CreateResponse(HttpStatusCode.OK, data);
        }

        #endregion
    }

    public class UploadRequest<T>
    {
        public List<T> Records { get; set; }
        public SyncRequest SyncRequest { get; set; }
    }

    public class SyncLogQueryRequest
    {
        public DateTime? StartTime { get; set; }
        public DateTime? EndTime { get; set; }
        public string SyncType { get; set; }
        public string TableName { get; set; }
        public string UserName { get; set; }
        public int Page { get; set; } = 0;
        public int PageSize { get; set; } = 20;
    }
}