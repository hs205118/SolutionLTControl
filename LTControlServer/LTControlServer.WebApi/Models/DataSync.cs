using System;
using System.Collections.Generic;

namespace LTControlServer.WebApi.Models.DataSync
{
    #region 通用请求/响应模型

    /// <summary>
    /// 下载请求（增量同步）
    /// </summary>
    public class DownloadRequest
    {
        /// <summary>
        /// 客户端最后同步时间（ISO 8601格式）
        /// </summary>
        public string LastSyncTime { get; set; }
    }

    /// <summary>
    /// 上传失败项
    /// </summary>
    public class FailedItem
    {
        public string UId { get; set; }
        public string Reason { get; set; }
    }

    #endregion

    #region 分类相关

    public class UploadClassificationsRequest
    {
        public List<ClassificationDto> Classifications { get; set; }
    }

    public class UploadClassificationsResponse
    {
        public int SuccessCount { get; set; }
        public List<FailedItem> FailedItems { get; set; }
    }

    public class ClassificationDto
    {
        public string UId { get; set; }
        public string ParentUId { get; set; }
        public string Name { get; set; }
        public int Order { get; set; }
        public DateTime? CreateTime { get; set; }
        public DateTime? UpdateTime { get; set; }
        public bool IsDeleted { get; set; }
    }

    #endregion

    #region 数据采集记录相关

    public class UploadCollectionRecordsRequest
    {
        public List<CollectionRecordDto> Records { get; set; }
    }

    public class UploadRecordsResponse
    {
        public int SuccessCount { get; set; }
        public List<FailedItem> FailedItems { get; set; }
    }

    public class CollectionRecordDto
    {
        public string UId { get; set; }
        public string DataCollectionClassificationUId { get; set; }
        public DateTime? CreateTime { get; set; }
        public DateTime? UpdateTime { get; set; }
        public bool IsDeleted { get; set; }
        public List<PacketDto> Packets { get; set; }
    }

    public class PacketDto
    {
        public string UId { get; set; }
        public int DecimalPlaces { get; set; }
        public double Value { get; set; }
        public DateTime? CreateTime { get; set; }
        public DateTime? UpdateTime { get; set; }
    }

    #endregion

    #region 巡检记录相关

    public class UploadInspectionRecordsRequest
    {
        public List<InspectionRecordDto> Records { get; set; }
    }

    public class InspectionRecordDto
    {
        public string UId { get; set; }
        public DateTime? CreateTime { get; set; }
        public DateTime? UpdateTime { get; set; }
        public bool IsDeleted { get; set; }
        public List<InspectionPointDto> Points { get; set; }
    }

    public class InspectionPointDto
    {
        public string UId { get; set; }
        public string PointName { get; set; }
        public string PointMark { get; set; }
        public int PointOrder { get; set; }
        public DateTime? CreateTime { get; set; }
        public DateTime? UpdateTime { get; set; }
        public List<PacketDto> Packets { get; set; }
    }

    #endregion
}