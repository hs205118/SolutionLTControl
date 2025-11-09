using LTControlServer.Entity;
using LTControlServer.Service.Abstracts;
using LTControlServer.WebApi.Models.DataSync;
using System;
using System.Collections.Generic;
using System.Data.Entity;
using System.Linq;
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
        public IUserService userService { get; set; }
        public IDataCollectionClassificationService classificationService { get; set; }
        public IDataCollectionRecordService collectionRecordService { get; set; }
        public IDataCollectionPacketService collectionPacketService { get; set; }
        public IDataInspectionRecordService inspectionRecordService { get; set; }
        public IDataInspectionPointService inspectionPointService { get; set; }
        public IDataInspectionPacketService inspectionPacketService { get; set; }

        #region 辅助方法

        /// <summary>
        /// 从 JWT Token 获取当前用户 ID
        /// </summary>
        private int GetCurrentUserId()
        {
            var identity = (ClaimsIdentity)User.Identity;
            var userIdClaim = identity.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userIdClaim) || !int.TryParse(userIdClaim, out int userId))
            {
                throw new UnauthorizedAccessException("无效的用户身份");
            }
            return userId;
        }

        /// <summary>
        /// 从 JWT Token 获取当前用户名
        /// </summary>
        private string GetCurrentUserName()
        {
            var identity = (ClaimsIdentity)User.Identity;
            return identity.Name ?? string.Empty;
        }

        /// <summary>
        /// 检查用户是否有权限访问指定分类（预留扩展：未来支持共享）
        /// </summary>
        private bool CanAccessClassification(int userId, string classificationUId)
        {
            var classification = classificationService.GetOne(c => c.UId == classificationUId && !c.IsDeleted);
            if (classification == null) return false;

            // 当前逻辑：只能访问自己的分类
            // TODO: 未来扩展：添加 ClassificationPermissionEntity 表实现分类共享
            return classification.UserId == userId;
        }

        #endregion

        #region 1. 数据采集分类同步

        /// <summary>
        /// 上传数据采集分类（批量）
        /// </summary>
        [HttpPost]
        [Route("uploadCollectionClassifications")]
        public IHttpActionResult UploadCollectionClassifications([FromBody] UploadClassificationsRequest request)
        {
            try
            {
                int currentUserId = GetCurrentUserId();

                if (request?.Classifications == null || !request.Classifications.Any())
                {
                    return Ok(new { Success = false, Message = "无有效数据" });
                }

                var result = new UploadClassificationsResponse
                {
                    SuccessCount = 0,
                    FailedItems = new List<FailedItem>()
                };

                bool success = classificationService.RunTransaction(db =>
                {
                    foreach (var item in request.Classifications)
                    {
                        try
                        {
                            // 验证必填字段
                            if (string.IsNullOrEmpty(item.UId) || string.IsNullOrEmpty(item.Name))
                            {
                                result.FailedItems.Add(new FailedItem
                                {
                                    UId = item.UId ?? "null",
                                    Reason = "UId或Name为空"
                                });
                                continue;
                            }

                            var existing = classificationService.GetOne(c => c.UId == item.UId);

                            if (existing == null)
                            {
                                // 新增
                                var newEntity = new DataCollectionClassificationEntity
                                {
                                    UId = item.UId,
                                    UserId = currentUserId,
                                    ParentUId = item.ParentUId,
                                    Name = item.Name,
                                    Order = item.Order,
                                    CreateDateTime = item.CreateTime ?? DateTime.Now,
                                    UpdateTime = DateTime.Now
                                };
                                db.Set<DataCollectionClassificationEntity>().Add(newEntity);
                            }
                            else
                            {
                                // 验证权限
                                if (existing.UserId != currentUserId)
                                {
                                    result.FailedItems.Add(new FailedItem
                                    {
                                        UId = item.UId,
                                        Reason = "无权限修改此分类"
                                    });
                                    continue;
                                }

                                // 更新
                                existing.Name = item.Name;
                                existing.ParentUId = item.ParentUId;
                                existing.Order = item.Order;
                                existing.UpdateTime = DateTime.Now;
                                existing.IsDeleted = item.IsDeleted;

                                db.Entry(existing).State = EntityState.Modified;
                            }

                            result.SuccessCount++;
                        }
                        catch (Exception ex)
                        {
                            result.FailedItems.Add(new FailedItem
                            {
                                UId = item.UId ?? "unknown",
                                Reason = ex.Message
                            });
                        }
                    }
                });

                if (!success)
                {
                    return Ok(new { Success = false, Message = "数据库事务失败" });
                }

                return Ok(new
                {
                    Success = true,
                    Message = "同步完成",
                    Data = result
                });
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = $"服务器错误: {ex.Message}" });
            }
        }

        /// <summary>
        /// 下载数据采集分类（增量同步）
        /// </summary>
        [HttpPost]
        [Route("downloadCollectionClassifications")]
        public IHttpActionResult DownloadCollectionClassifications([FromBody] DownloadRequest request)
        {
            try
            {
                int currentUserId = GetCurrentUserId();

                // 解析客户端最后同步时间
                DateTime? lastSyncTime = null;
                if (!string.IsNullOrEmpty(request?.LastSyncTime))
                {
                    lastSyncTime = DateTime.Parse(request.LastSyncTime);
                }

                // 查询当前用户的分类（增量）
                var query = classificationService.Query(c => c.UserId == currentUserId);

                if (lastSyncTime.HasValue)
                {
                    query = query.Where(c => c.UpdateTime > lastSyncTime.Value);
                }

                var classifications = query
                    .OrderBy(c => c.Order)
                    .Select(c => new ClassificationDto
                    {
                        UId = c.UId,
                        ParentUId = c.ParentUId,
                        Name = c.Name,
                        Order = c.Order,
                        CreateTime = c.CreateTime,
                        UpdateTime = c.UpdateTime,
                        IsDeleted = c.IsDeleted
                    })
                    .ToList();

                return Ok(new
                {
                    Success = true,
                    Message = "查询成功",
                    ServerTime = DateTime.Now.ToString("yyyy-MM-ddTHH:mm:ss.fff"),
                    Data = classifications
                });
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = $"服务器错误: {ex.Message}" });
            }
        }

        #endregion

        #region 2. 数据采集记录同步

        /// <summary>
        /// 上传数据采集记录（批量，包含关联的数据包）
        /// </summary>
        [HttpPost]
        [Route("uploadCollectionRecords")]
        public IHttpActionResult UploadCollectionRecords([FromBody] UploadCollectionRecordsRequest request)
        {
            try
            {
                int currentUserId = GetCurrentUserId();

                if (request?.Records == null || !request.Records.Any())
                {
                    return Ok(new { Success = false, Message = "无有效数据" });
                }

                var result = new UploadRecordsResponse
                {
                    SuccessCount = 0,
                    FailedItems = new List<FailedItem>()
                };

                bool success = collectionRecordService.RunTransaction(db =>
                {
                    foreach (var item in request.Records)
                    {
                        try
                        {
                            // 验证必填字段
                            if (string.IsNullOrEmpty(item.UId) || string.IsNullOrEmpty(item.DataCollectionClassificationUId))
                            {
                                result.FailedItems.Add(new FailedItem
                                {
                                    UId = item.UId ?? "null",
                                    Reason = "UId或分类UId为空"
                                });
                                continue;
                            }

                            // 验证分类权限
                            if (!CanAccessClassification(currentUserId, item.DataCollectionClassificationUId))
                            {
                                result.FailedItems.Add(new FailedItem
                                {
                                    UId = item.UId,
                                    Reason = "分类不存在或无访问权限"
                                });
                                continue;
                            }

                            var existing = collectionRecordService.GetOne(r => r.UId == item.UId);

                            if (existing == null)
                            {
                                // 新增记录
                                var newRecord = new DataCollectionRecordEntity
                                {
                                    UId = item.UId,
                                    DataCollectionClassificationUId = item.DataCollectionClassificationUId,
                                    CreateDateTime = item.CreateTime ?? DateTime.Now,
                                    UpdateTime = DateTime.Now
                                };
                                var addedRecord = db.Set<DataCollectionRecordEntity>().Add(newRecord);

                                // 添加关联的数据包
                                if (item.Packets != null)
                                {
                                    foreach (var packet in item.Packets)
                                    {
                                        db.Set<DataCollectionPacketEntity>().Add(new DataCollectionPacketEntity
                                        {
                                            UId = packet.UId,
                                            DataCollectionRecordUId = item.UId,
                                            DecimalPlaces = packet.DecimalPlaces,
                                            Value = packet.Value,
                                            CreateDateTime = packet.CreateTime ?? DateTime.Now,
                                            UpdateTime = DateTime.Now
                                        });
                                    }
                                }
                            }
                            else
                            {
                                // 更新记录
                                existing.DataCollectionClassificationUId = item.DataCollectionClassificationUId;
                                existing.UpdateTime = DateTime.Now;
                                existing.IsDeleted = item.IsDeleted;
                                db.Entry(existing).State = EntityState.Modified;

                                // 更新数据包（删除旧的，插入新的）
                                var oldPackets = db.Set<DataCollectionPacketEntity>()
                                    .Where(p => p.DataCollectionRecordUId == item.UId);
                                db.Set<DataCollectionPacketEntity>().RemoveRange(oldPackets);

                                if (item.Packets != null)
                                {
                                    foreach (var packet in item.Packets)
                                    {
                                        db.Set<DataCollectionPacketEntity>().Add(new DataCollectionPacketEntity
                                        {
                                            UId = packet.UId,
                                            DataCollectionRecordUId = item.UId,
                                            DecimalPlaces = packet.DecimalPlaces,
                                            Value = packet.Value,
                                            CreateDateTime = packet.CreateTime ?? DateTime.Now,
                                            UpdateTime = DateTime.Now
                                        });
                                    }
                                }
                            }

                            result.SuccessCount++;
                        }
                        catch (Exception ex)
                        {
                            result.FailedItems.Add(new FailedItem
                            {
                                UId = item.UId ?? "unknown",
                                Reason = ex.Message
                            });
                        }
                    }
                });

                if (!success)
                {
                    return Ok(new { Success = false, Message = "数据库事务失败" });
                }

                return Ok(new
                {
                    Success = true,
                    Message = "同步完成",
                    Data = result
                });
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = $"服务器错误: {ex.Message}" });
            }
        }

        /// <summary>
        /// 下载数据采集记录（增量同步，包含数据包）
        /// </summary>
        [HttpPost]
        [Route("downloadCollectionRecords")]
        public IHttpActionResult DownloadCollectionRecords([FromBody] DownloadRequest request)
        {
            try
            {
                int currentUserId = GetCurrentUserId();

                // 解析客户端最后同步时间
                DateTime? lastSyncTime = null;
                if (!string.IsNullOrEmpty(request?.LastSyncTime))
                {
                    lastSyncTime = DateTime.Parse(request.LastSyncTime);
                }

                // 查询当前用户有权访问的分类
                var accessibleClassificationUIds = classificationService
                    .Query(c => c.UserId == currentUserId && !c.IsDeleted)
                    .Select(c => c.UId)
                    .ToList();

                // 查询记录（增量）
                var query = collectionRecordService.Query(r =>
                    accessibleClassificationUIds.Contains(r.DataCollectionClassificationUId));

                if (lastSyncTime.HasValue)
                {
                    query = query.Where(r => r.UpdateTime > lastSyncTime.Value);
                }

                var records = query.ToList();

                // 组装数据包
                var recordUIds = records.Select(r => r.UId).ToList();
                var packets = collectionPacketService
                    .Query(p => recordUIds.Contains(p.DataCollectionRecordUId))
                    .ToList();

                var result = records.Select(r => new CollectionRecordDto
                {
                    UId = r.UId,
                    DataCollectionClassificationUId = r.DataCollectionClassificationUId,
                    CreateTime = r.CreateDateTime,
                    UpdateTime = r.UpdateTime,
                    IsDeleted = r.IsDeleted,
                    Packets = packets
                        .Where(p => p.DataCollectionRecordUId == r.UId)
                        .Select(p => new PacketDto
                        {
                            UId = p.UId,
                            DecimalPlaces = p.DecimalPlaces,
                            Value = p.Value,
                            CreateTime = p.CreateTime,
                            UpdateTime = p.UpdateTime
                        })
                        .ToList()
                }).ToList();

                return Ok(new
                {
                    Success = true,
                    Message = "查询成功",
                    ServerTime = DateTime.Now.ToString("yyyy-MM-ddTHH:mm:ss.fff"),
                    Data = result
                });
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = $"服务器错误: {ex.Message}" });
            }
        }

        #endregion

        #region 3. 数据巡检记录同步

        /// <summary>
        /// 上传巡检记录（批量，包含检查点和数据包）
        /// </summary>
        [HttpPost]
        [Route("uploadInspectionRecords")]
        public IHttpActionResult UploadInspectionRecords([FromBody] UploadInspectionRecordsRequest request)
        {
            try
            {
                int currentUserId = GetCurrentUserId();

                if (request?.Records == null || !request.Records.Any())
                {
                    return Ok(new { Success = false, Message = "无有效数据" });
                }

                var result = new UploadRecordsResponse
                {
                    SuccessCount = 0,
                    FailedItems = new List<FailedItem>()
                };

                bool success = inspectionRecordService.RunTransaction(db =>
                {
                    foreach (var item in request.Records)
                    {
                        try
                        {
                            if (string.IsNullOrEmpty(item.UId))
                            {
                                result.FailedItems.Add(new FailedItem
                                {
                                    UId = "null",
                                    Reason = "UId为空"
                                });
                                continue;
                            }

                            var existing = inspectionRecordService.GetOne(r => r.UId == item.UId);

                            if (existing == null)
                            {
                                // 新增记录
                                var newRecord = new DataInspectionRecordEntity
                                {
                                    UId = item.UId,
                                    CreateDateTime = item.CreateTime ?? DateTime.Now,
                                    UpdateTime = DateTime.Now
                                    // TODO: 添加其他字段（Photo、Location等）
                                };
                                db.Set<DataInspectionRecordEntity>().Add(newRecord);

                                // 添加检查点和数据包
                                if (item.Points != null)
                                {
                                    foreach (var point in item.Points)
                                    {
                                        var newPoint = new DataInspectionPointEntity
                                        {
                                            UId = point.UId,
                                            DataInspectionRecordUId = item.UId,
                                            PointName = point.PointName,
                                            PointMark = point.PointMark,
                                            PointOrder = point.PointOrder,
                                            CreateDateTime = point.CreateTime ?? DateTime.Now,
                                            UpdateTime = DateTime.Now
                                        };
                                        db.Set<DataInspectionPointEntity>().Add(newPoint);

                                        if (point.Packets != null)
                                        {
                                            foreach (var packet in point.Packets)
                                            {
                                                db.Set<DataInspectionPacketEntity>().Add(new DataInspectionPacketEntity
                                                {
                                                    UId = packet.UId,
                                                    DataInspectionRecordUId = point.UId,
                                                    DecimalPlaces = packet.DecimalPlaces,
                                                    Value = packet.Value,
                                                    CreateDateTime = packet.CreateTime ?? DateTime.Now,
                                                    UpdateTime = DateTime.Now
                                                });
                                            }
                                        }
                                    }
                                }
                            }
                            else
                            {
                                // 更新记录
                                existing.UpdateTime = DateTime.Now;
                                existing.IsDeleted = item.IsDeleted;
                                db.Entry(existing).State = EntityState.Modified;

                                // 删除旧的检查点和数据包
                                var oldPoints = db.Set<DataInspectionPointEntity>()
                                    .Where(p => p.DataInspectionRecordUId == item.UId)
                                    .ToList();

                                foreach (var oldPoint in oldPoints)
                                {
                                    var oldPackets = db.Set<DataInspectionPacketEntity>()
                                        .Where(pk => pk.DataInspectionRecordUId == oldPoint.UId);
                                    db.Set<DataInspectionPacketEntity>().RemoveRange(oldPackets);
                                }
                                db.Set<DataInspectionPointEntity>().RemoveRange(oldPoints);

                                // 插入新的检查点和数据包
                                if (item.Points != null)
                                {
                                    foreach (var point in item.Points)
                                    {
                                        var newPoint = new DataInspectionPointEntity
                                        {
                                            UId = point.UId,
                                            DataInspectionRecordUId = item.UId,
                                            PointName = point.PointName,
                                            PointMark = point.PointMark,
                                            PointOrder = point.PointOrder,
                                            CreateDateTime = point.CreateTime ?? DateTime.Now,
                                            UpdateTime = DateTime.Now
                                        };
                                        db.Set<DataInspectionPointEntity>().Add(newPoint);

                                        if (point.Packets != null)
                                        {
                                            foreach (var packet in point.Packets)
                                            {
                                                db.Set<DataInspectionPacketEntity>().Add(new DataInspectionPacketEntity
                                                {
                                                    UId = packet.UId,
                                                    DataInspectionRecordUId = point.UId,
                                                    DecimalPlaces = packet.DecimalPlaces,
                                                    Value = packet.Value,
                                                    CreateDateTime = packet.CreateTime ?? DateTime.Now,
                                                    UpdateTime = DateTime.Now
                                                });
                                            }
                                        }
                                    }
                                }
                            }

                            result.SuccessCount++;
                        }
                        catch (Exception ex)
                        {
                            result.FailedItems.Add(new FailedItem
                            {
                                UId = item.UId ?? "unknown",
                                Reason = ex.Message
                            });
                        }
                    }
                });

                if (!success)
                {
                    return Ok(new { Success = false, Message = "数据库事务失败" });
                }

                return Ok(new
                {
                    Success = true,
                    Message = "同步完成",
                    Data = result
                });
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = $"服务器错误: {ex.Message}" });
            }
        }

        /// <summary>
        /// 下载巡检记录（增量同步，包含检查点和数据包）
        /// </summary>
        [HttpPost]
        [Route("downloadInspectionRecords")]
        public IHttpActionResult DownloadInspectionRecords([FromBody] DownloadRequest request)
        {
            try
            {
                int currentUserId = GetCurrentUserId();

                // 解析客户端最后同步时间
                DateTime? lastSyncTime = null;
                if (!string.IsNullOrEmpty(request?.LastSyncTime))
                {
                    lastSyncTime = DateTime.Parse(request.LastSyncTime);
                }

                // 查询记录（增量）
                // TODO: 未来扩展：根据权限查询可访问的记录
                var query = inspectionRecordService.Query(r => !r.IsDeleted);

                if (lastSyncTime.HasValue)
                {
                    query = query.Where(r => r.UpdateTime > lastSyncTime.Value);
                }

                var records = query.ToList();
                var recordUIds = records.Select(r => r.UId).ToList();

                // 查询检查点
                var points = inspectionPointService
                    .Query(p => recordUIds.Contains(p.DataInspectionRecordUId))
                    .ToList();

                var pointUIds = points.Select(p => p.UId).ToList();

                // 查询数据包
                var packets = inspectionPacketService
                    .Query(pk => pointUIds.Contains(pk.DataInspectionRecordUId))
                    .ToList();

                // 组装结果
                var result = records.Select(r => new InspectionRecordDto
                {
                    UId = r.UId,
                    CreateTime = r.CreateDateTime,
                    UpdateTime = r.UpdateTime,
                    IsDeleted = r.IsDeleted,
                    Points = points
                        .Where(p => p.DataInspectionRecordUId == r.UId)
                        .Select(p => new InspectionPointDto
                        {
                            UId = p.UId,
                            PointName = p.PointName,
                            PointMark = p.PointMark,
                            PointOrder = p.PointOrder,
                            CreateTime = p.CreateTime,
                            UpdateTime = p.UpdateTime,
                            Packets = packets
                                .Where(pk => pk.DataInspectionRecordUId == p.UId)
                                .Select(pk => new PacketDto
                                {
                                    UId = pk.UId,
                                    DecimalPlaces = pk.DecimalPlaces,
                                    Value = pk.Value,
                                    CreateTime = pk.CreateTime,
                                    UpdateTime = pk.UpdateTime
                                })
                                .ToList()
                        })
                        .ToList()
                }).ToList();

                return Ok(new
                {
                    Success = true,
                    Message = "查询成功",
                    ServerTime = DateTime.Now.ToString("yyyy-MM-ddTHH:mm:ss.fff"),
                    Data = result
                });
            }
            catch (Exception ex)
            {
                return Ok(new { Success = false, Message = $"服务器错误: {ex.Message}" });
            }
        }

        #endregion
    }
}