using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Linq.Expressions;
using System.Text;
using System.Web.Mvc;
using LTControlServer.Core.Extentions;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.Service.Utils;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    /// <summary>
    /// 普通用户数据查看
    /// </summary>
    public class UserDataController : AdmBaseController
    {
        public IDataCollectionRecordService dataCollectionRecordService { get; set; }
        public IDataCollectionPacketService dataCollectionPacketService { get; set; }
        public IDataInspectionRecordService dataInspectionRecordService { get; set; }
        public IDataInspectionPointService dataInspectionPointService { get; set; }
        public IDataInspectionPacketService dataInspectionPacketService { get; set; }

        #region Page

        /// <summary>
        /// 采集记录页面
        /// </summary>
        public ActionResult CollectionRecords(int moudleId, int menuId, int btnId)
        {
            return View();
        }

        /// <summary>
        /// 巡检记录页面
        /// </summary>
        public ActionResult InspectionRecords(int moudleId, int menuId, int btnId)
        {
            return View();
        }

        #endregion

        #region Ajax

        /// <summary>
        /// 获取采集记录列表（layui table 格式）
        /// </summary>
        [HttpGet]
        public JsonResult GetCollectionRecords(string startTime, string endTime, string keyword, int page = 1, int limit = 20)
        {
            try
            {
                string loginName = CurrentUser.LoginName;
                Expression<Func<DataCollectionRecordDto, bool>> exp = item => item.UserCode == loginName && !item.IsDeleted;

                if (!string.IsNullOrWhiteSpace(startTime))
                {
                    DateTime dtStart = DateTime.Parse(startTime);
                    exp = exp.And(item => item.CreateDateTime >= dtStart);
                }
                if (!string.IsNullOrWhiteSpace(endTime))
                {
                    DateTime dtEnd = DateTime.Parse(endTime).AddDays(1);
                    exp = exp.And(item => item.CreateDateTime < dtEnd);
                }
                if (!string.IsNullOrWhiteSpace(keyword))
                {
                    exp = exp.And(item => item.ShowName.Contains(keyword) || item.MtName.Contains(keyword));
                }

                int totalCount = dataCollectionRecordService.GetCount(exp);

                var queryBase = new QueryBase
                {
                    Start = (page - 1) * limit,
                    Length = limit,
                    Draw = 0
                };

                var records = dataCollectionRecordService.GetWithPages(queryBase, exp, "CreateDateTime", "desc");

                var dataList = new List<object>();
                if (records != null && records.data != null)
                {
                    foreach (var record in records.data)
                    {
                        // 获取该记录下的packets
                        string recordUId = record.UId;
                        var packets = dataCollectionPacketService.Query(
                            item => item.DataCollectionRecordUId == recordUId && !item.IsDeleted,
                            item => item.Id, false);

                        var packetList = packets.Select(p => new
                        {
                            p.Id,
                            p.UniteName,
                            p.DecimalPlaces,
                            p.Value,
                            CreateTime = p.CreateDateTime.ToString("yyyy-MM-dd HH:mm:ss")
                        }).ToList();

                        dataList.Add(new
                        {
                            record.Id,
                            record.UId,
                            ShowName = string.IsNullOrEmpty(record.ShowName) ? record.MtName : record.ShowName,
                            MtName = record.MtName ?? "",
                            CreateTime = record.CreateDateTime.ToString("yyyy-MM-dd HH:mm:ss"),
                            PacketCount = packetList.Count,
                            Packets = packetList
                        });
                    }
                }

                return Json(new { code = 0, count = totalCount, data = dataList, msg = "" }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { code = -1, count = 0, data = new List<object>(), msg = "查询失败：" + ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        /// <summary>
        /// 获取巡检记录列表（layui table 格式）
        /// </summary>
        [HttpGet]
        public JsonResult GetInspectionRecords(string startTime, string endTime, string keyword, int page = 1, int limit = 20)
        {
            try
            {
                string loginName = CurrentUser.LoginName;
                Expression<Func<DataInspectionRecordDto, bool>> exp = item => item.UserCode == loginName && !item.IsDeleted;

                if (!string.IsNullOrWhiteSpace(startTime))
                {
                    DateTime dtStart = DateTime.Parse(startTime);
                    exp = exp.And(item => item.CreateDateTime >= dtStart);
                }
                if (!string.IsNullOrWhiteSpace(endTime))
                {
                    DateTime dtEnd = DateTime.Parse(endTime).AddDays(1);
                    exp = exp.And(item => item.CreateDateTime < dtEnd);
                }
                if (!string.IsNullOrWhiteSpace(keyword))
                {
                    exp = exp.And(item => item.InspectionName.Contains(keyword) || item.InspectionPerson.Contains(keyword));
                }

                int totalCount = dataInspectionRecordService.GetCount(exp);

                var queryBase = new QueryBase
                {
                    Start = (page - 1) * limit,
                    Length = limit,
                    Draw = 0
                };

                var records = dataInspectionRecordService.GetWithPages(queryBase, exp, "CreateDateTime", "desc");

                var dataList = new List<object>();
                if (records != null && records.data != null)
                {
                    foreach (var record in records.data)
                    {
                        string recordUId = record.UId;
                        var points = dataInspectionPointService.Query(
                            item => item.DataInspectionRecordUId == recordUId && !item.IsDeleted,
                            item => item.PointOrder, false);

                        var pointList = new List<object>();
                        foreach (var point in points)
                        {
                            string pointUId = point.UId;
                            var packets = dataInspectionPacketService.Query(
                                item => item.DataInspectionPointUId == pointUId && !item.IsDeleted,
                                item => item.Id, false);

                            pointList.Add(new
                            {
                                point.Id,
                                point.PointName,
                                point.PointMark,
                                point.PointOrder,
                                ShowName = string.IsNullOrEmpty(point.ShowName) ? point.MtName : point.ShowName,
                                point.MtName,
                                point.UniteName,
                                Packets = packets.Select(p => new
                                {
                                    p.Id,
                                    p.DecimalPlaces,
                                    p.Value,
                                    CreateTime = p.CreateDateTime.ToString("yyyy-MM-dd HH:mm:ss")
                                }).ToList()
                            });
                        }

                        dataList.Add(new
                        {
                            record.Id,
                            record.UId,
                            record.InspectionName,
                            InspectionTime = record.InspectionTime.HasValue
                                ? record.InspectionTime.Value.ToString("yyyy-MM-dd HH:mm:ss")
                                : "",
                            record.InspectionPerson,
                            record.Location,
                            record.InspectionMark,
                            CreateTime = record.CreateDateTime.ToString("yyyy-MM-dd HH:mm:ss"),
                            PointCount = pointList.Count,
                            Points = pointList
                        });
                    }
                }

                return Json(new { code = 0, count = totalCount, data = dataList, msg = "" }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { code = -1, count = 0, data = new List<object>(), msg = "查询失败：" + ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        /// <summary>
        /// 导出采集记录Excel（CSV格式）
        /// </summary>
        [HttpGet]
        public ActionResult ExportCollectionExcel(string startTime, string endTime, string keyword)
        {
            try
            {
                string loginName = CurrentUser.LoginName;
                Expression<Func<DataCollectionRecordDto, bool>> exp = item => item.UserCode == loginName && !item.IsDeleted;

                if (!string.IsNullOrWhiteSpace(startTime))
                {
                    DateTime dtStart = DateTime.Parse(startTime);
                    exp = exp.And(item => item.CreateDateTime >= dtStart);
                }
                if (!string.IsNullOrWhiteSpace(endTime))
                {
                    DateTime dtEnd = DateTime.Parse(endTime).AddDays(1);
                    exp = exp.And(item => item.CreateDateTime < dtEnd);
                }
                if (!string.IsNullOrWhiteSpace(keyword))
                {
                    exp = exp.And(item => item.ShowName.Contains(keyword) || item.MtName.Contains(keyword));
                }

                var allRecords = dataCollectionRecordService.Query(exp, item => item.CreateDateTime, true);

                var rows = new List<string[]>();
                int index = 1;
                foreach (var record in allRecords)
                {
                    string recordUId = record.UId;
                    var packets = dataCollectionPacketService.Query(
                        item => item.DataCollectionRecordUId == recordUId && !item.IsDeleted,
                        item => item.Id, false);

                    if (packets.Count == 0)
                    {
                        rows.Add(new[]
                        {
                            index.ToString(),
                            string.IsNullOrEmpty(record.ShowName) ? record.MtName : record.ShowName,
                            record.CreateDateTime.ToString("yyyy-MM-dd HH:mm:ss"),
                            "",
                            record.MtName ?? "",
                            ""
                        });
                        index++;
                    }
                    else
                    {
                        foreach (var packet in packets)
                        {
                            rows.Add(new[]
                            {
                                index.ToString(),
                                string.IsNullOrEmpty(record.ShowName) ? record.MtName : record.ShowName,
                                record.CreateDateTime.ToString("yyyy-MM-dd HH:mm:ss"),
                                packet.Value.ToString(),
                                record.MtName ?? "",
                                packet.UniteName ?? ""
                            });
                            index++;
                        }
                    }
                }

                string[] headers = { "序号", "设备名称", "创建时间", "值", "物料名称", "单位" };
                byte[] bytes = ExcelExportHelper.ExportToCsv(headers, rows);

                string fileName = "采集记录_" + DateTime.Now.ToString("yyyyMMddHHmmss") + ".csv";
                return File(bytes, "text/csv", fileName);
            }
            catch (Exception ex)
            {
                return Content("导出失败：" + ex.Message);
            }
        }

        /// <summary>
        /// 导出巡检记录Excel（CSV格式）
        /// </summary>
        [HttpGet]
        public ActionResult ExportInspectionExcel(string startTime, string endTime, string keyword)
        {
            try
            {
                string loginName = CurrentUser.LoginName;
                Expression<Func<DataInspectionRecordDto, bool>> exp = item => item.UserCode == loginName && !item.IsDeleted;

                if (!string.IsNullOrWhiteSpace(startTime))
                {
                    DateTime dtStart = DateTime.Parse(startTime);
                    exp = exp.And(item => item.CreateDateTime >= dtStart);
                }
                if (!string.IsNullOrWhiteSpace(endTime))
                {
                    DateTime dtEnd = DateTime.Parse(endTime).AddDays(1);
                    exp = exp.And(item => item.CreateDateTime < dtEnd);
                }
                if (!string.IsNullOrWhiteSpace(keyword))
                {
                    exp = exp.And(item => item.InspectionName.Contains(keyword) || item.InspectionPerson.Contains(keyword));
                }

                var allRecords = dataInspectionRecordService.Query(exp, item => item.CreateDateTime, true);

                var rows = new List<string[]>();
                foreach (var record in allRecords)
                {
                    string recordUId = record.UId;
                    var points = dataInspectionPointService.Query(
                        item => item.DataInspectionRecordUId == recordUId && !item.IsDeleted,
                        item => item.PointOrder, false);

                    if (points.Count == 0)
                    {
                        rows.Add(new[]
                        {
                            record.InspectionName ?? "",
                            record.InspectionTime.HasValue ? record.InspectionTime.Value.ToString("yyyy-MM-dd HH:mm:ss") : "",
                            record.InspectionPerson ?? "",
                            record.Location ?? "",
                            record.InspectionMark ?? "",
                            "",
                            "",
                            "",
                            "",
                            "",
                            "",
                            ""
                        });
                    }
                    else
                    {
                        foreach (var point in points)
                        {
                            string pointUId = point.UId;
                            var packets = dataInspectionPacketService.Query(
                                item => item.DataInspectionPointUId == pointUId && !item.IsDeleted,
                                item => item.Id, false);

                            if (packets.Count == 0)
                            {
                                rows.Add(new[]
                                {
                                    record.InspectionName ?? "",
                                    record.InspectionTime.HasValue ? record.InspectionTime.Value.ToString("yyyy-MM-dd HH:mm:ss") : "",
                                    record.InspectionPerson ?? "",
                                    record.Location ?? "",
                                    record.InspectionMark ?? "",
                                    point.PointName ?? "",
                                    string.IsNullOrEmpty(point.ShowName) ? point.MtName : point.ShowName,
                                    point.PointMark ?? "",
                                    point.UniteName ?? "",
                                    "",
                                    "",
                                    ""
                                });
                            }
                            else
                            {
                                foreach (var packet in packets)
                                {
                                    rows.Add(new[]
                                    {
                                        record.InspectionName ?? "",
                                        record.InspectionTime.HasValue ? record.InspectionTime.Value.ToString("yyyy-MM-dd HH:mm:ss") : "",
                                        record.InspectionPerson ?? "",
                                        record.Location ?? "",
                                        record.InspectionMark ?? "",
                                        point.PointName ?? "",
                                        string.IsNullOrEmpty(point.ShowName) ? point.MtName : point.ShowName,
                                        point.PointMark ?? "",
                                        point.UniteName ?? "",
                                        packet.Value.ToString(),
                                        "",
                                        packet.CreateDateTime.ToString("yyyy-MM-dd HH:mm:ss")
                                    });
                                }
                            }
                        }
                    }
                }

                string[] headers = { "巡检名称", "巡检时间", "巡检人", "地点", "备注", "测点", "设备", "测点备注", "单位", "值", "测量项", "测量时间" };
                byte[] bytes = ExcelExportHelper.ExportToCsv(headers, rows);

                string fileName = "巡检记录_" + DateTime.Now.ToString("yyyyMMddHHmmss") + ".csv";
                return File(bytes, "text/csv", fileName);
            }
            catch (Exception ex)
            {
                return Content("导出失败：" + ex.Message);
            }
        }

        #endregion
    }
}
