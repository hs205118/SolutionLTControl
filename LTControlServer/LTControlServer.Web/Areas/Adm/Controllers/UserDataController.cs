using System;
using System.Collections.Generic;
using System.Linq;
using System.Linq.Expressions;
using System.Web.Mvc;
using LTControlServer.Core.Extentions;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using LTControlServer.Service.Enum;
using LTControlServer.Service.Utils;

namespace LTControlServer.Web.Areas.Adm.Controllers
{
    /// <summary>
    /// 用户数据查看（管理员可选择用户，普通用户只能查看自己的数据）
    /// </summary>
    public class UserDataController : AdmBaseController
    {
        public IDataCollectionRecordService dataCollectionRecordService { get; set; }
        public IDataCollectionPacketService dataCollectionPacketService { get; set; }
        public IDataInspectionRecordService dataInspectionRecordService { get; set; }
        public IDataInspectionPointService dataInspectionPointService { get; set; }
        public IDataInspectionPacketService dataInspectionPacketService { get; set; }
        public IUserRoleService userRoleService { get; set; }

        /// <summary>
        /// 判断当前用户是否为管理员
        /// 修改时间：2026-04-15  修改原因：增加 try-catch 防止 userRoleService 查询异常导致页面崩溃
        /// </summary>
        private bool CheckIsAdmin()
        {
            try
            {
                if (!IsLogined || CurrentUser == null) return false;
                // 修改时间：2026-04-15  修改原因：将 CurrentUser.Id 提取到局部变量，修复 EF 表达式树 "值不能为 null。参数名: member" 异常
                var currentUserId = CurrentUser.Id;
                var roles = userRoleService.Query(
                    item => !item.IsDeleted && item.UserId == currentUserId,
                    item => item.Id, false);
                return roles != null && roles.Any(r => r.RoleId == 1);
            }
            catch (Exception ex)
            {
                LTControlServer.Core.Log.Logger.LogException("UserDataController.CheckIsAdmin", ex);
                return false;
            }
        }

        /// <summary>
        /// 获取有效的用户LoginName（管理员可查看指定用户，普通用户只能查看自己）
        /// </summary>
        private string GetEffectiveUserCode(string userCode, bool isAdmin)
        {
            if (isAdmin && !string.IsNullOrWhiteSpace(userCode))
                return userCode;
            return CurrentUser.LoginName;
        }

        #region Page

        public ActionResult CollectionRecords(int moudleId = 0, int menuId = 0, int btnId = 0)
        {
            //GetButtons(menuId);
            ViewBag.IsAdmin = CheckIsAdmin();
            return View();
        }

        public ActionResult InspectionRecords(int moudleId = 0, int menuId = 0, int btnId = 0)
        {
            //GetButtons(menuId);
            ViewBag.IsAdmin = CheckIsAdmin();
            return View();
        }

        #endregion

        #region Ajax

        /// <summary>
        /// 管理员获取用户列表（用于下拉选择）
        /// </summary>
        [HttpGet]
        public JsonResult GetUserList()
        {
            try
            {
                if (!CheckIsAdmin())
                    return Json(new { code = -1, data = new List<object>(), msg = "无权限" }, JsonRequestBehavior.AllowGet);

                var users = userService.Query(
                    item => !item.IsDeleted && item.Status == UserStatus.已激活,
                    item => item.LoginName, false);

                var list = users.Select(u => new
                {
                    u.LoginName,
                    DisplayName = string.IsNullOrEmpty(u.RealName) ? u.LoginName : u.RealName + " (" + u.LoginName + ")"
                }).ToList();

                return Json(new { code = 0, data = list }, JsonRequestBehavior.AllowGet);
            }
            catch (Exception ex)
            {
                return Json(new { code = -1, data = new List<object>(), msg = ex.Message }, JsonRequestBehavior.AllowGet);
            }
        }

        /// <summary>
        /// 获取采集记录列表
        /// </summary>
        [HttpGet]
        public JsonResult GetCollectionRecords(string startTime, string endTime, string keyword, string userCode = "", int page = 1, int limit = 20)
        {
            try
            {
                bool isAdmin = CheckIsAdmin();
                string effectiveUser = GetEffectiveUserCode(userCode, isAdmin);

                Expression<Func<DataCollectionRecordDto, bool>> exp = item => item.UserCode == effectiveUser && !item.IsDeleted;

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
        /// 获取巡检记录列表
        /// </summary>
        [HttpGet]
        public JsonResult GetInspectionRecords(string startTime, string endTime, string keyword, string userCode = "", int page = 1, int limit = 20)
        {
            try
            {
                bool isAdmin = CheckIsAdmin();
                string effectiveUser = GetEffectiveUserCode(userCode, isAdmin);

                Expression<Func<DataInspectionRecordDto, bool>> exp = item => item.UserCode == effectiveUser && !item.IsDeleted;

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
        public ActionResult ExportCollectionExcel(string startTime, string endTime, string keyword, string userCode = "")
        {
            try
            {
                bool isAdmin = CheckIsAdmin();
                string effectiveUser = GetEffectiveUserCode(userCode, isAdmin);

                Expression<Func<DataCollectionRecordDto, bool>> exp = item => item.UserCode == effectiveUser && !item.IsDeleted;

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
        public ActionResult ExportInspectionExcel(string startTime, string endTime, string keyword, string userCode = "")
        {
            try
            {
                bool isAdmin = CheckIsAdmin();
                string effectiveUser = GetEffectiveUserCode(userCode, isAdmin);

                Expression<Func<DataInspectionRecordDto, bool>> exp = item => item.UserCode == effectiveUser && !item.IsDeleted;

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
                            "", "", "", "", "", "", ""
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
                                    "", "", ""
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
