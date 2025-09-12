using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    public class SettingDto
    {
    }

    /// <summary>
    /// 
    /// </summary>
    public class NoticeQueryRequestDto : BaseRequestDto
    {

    }

    /// <summary>
    /// 
    /// </summary>
    public class PriceQueryRequestDto : BaseRequestDto
    {

    }

    /// <summary>
    /// 
    /// </summary>
    public class PriceQueryResponseDto
    {
        /// <summary>
        /// 
        /// </summary>
        public float Price { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public int GoodsTypeId { get; set; }
    }

    /// <summary>
    /// 
    /// </summary>
    public class NoticeUpdateResponseDto
    {
        /// <summary>
        /// 
        /// </summary>
        public bool Success { get; set; }

        /// <summary>
        /// 
        /// </summary>
        public string Message { get; set; }
    }

    /// <summary>
    /// 
    /// </summary>
    public class PriceUpdateResponseDto
    {  /// <summary>
       /// 
       /// </summary>
        public float Price { get; set; }
        /// <summary>
        /// 
        /// </summary>
        public int GoodsTypeId { get; set; }
        
    }

    /// <summary>
    /// 
    /// </summary>
    public class PriceUpdateRequestDto : BaseRequestDto
    {
        /// <summary>
        /// 
        /// </summary>
        public List<PriceQueryResponseDto> ListPrice { get; set; }
    }
    /// <summary>
    /// 
    /// </summary>
    public class NoticeUpdateRequestDto : BaseRequestDto
    {
        /// <summary>
        /// 公众号照片下载标题
        /// </summary>
        public string DownloadTitle { get; set; }

        /// <summary>
        /// 公众号照片下载内容
        /// </summary>
        public string DownloadContent { get; set; }

        /// <summary>
        /// 未上传底片通知
        /// </summary>
        public string Notice { get; set; }

        /// <summary>
        /// 未支付前通知
        /// </summary>
        public string NoticeNoPay { get; set; }

        /// <summary>
        /// 已支付后通知
        /// </summary>
        public string NoticeHavePay { get; set; }

        /// <summary>
        /// 文件删除后通知
        /// </summary>
        public string NoticeFileDeleted { get; set; }

        /// <summary>
        /// 延时扫码启用
        /// </summary>
        public bool EnablePhotoDelay { get; set; } = false;

        /// <summary>
        /// 延时扫码启用时间
        /// </summary>
        public DateTime PhotoDelayTime { get; set; } = DateTime.Now.AddHours(1);

        /// <summary>
        /// 默认为False，如果为true，则是管理员设置的通知。普通用户设置的通知优先于管理员的通知
        /// </summary>
        public bool IsDefault { get; set; }
    }

    /// <summary>
    /// 
    /// </summary>
    public class NoticeQueryResponseDto
    {
        /// <summary>
        /// 公众号照片下载标题
        /// </summary>
        public string DownloadTitle { get; set; }

        /// <summary>
        /// 公众号照片下载内容
        /// </summary>
        public string DownloadContent { get; set; }

        /// <summary>
        /// 未上传底片通知
        /// </summary>
        public string Notice { get; set; }

        /// <summary>
        /// 未支付前通知
        /// </summary>
        public string NoticeNoPay { get; set; }

        /// <summary>
        /// 已支付后通知
        /// </summary>
        public string NoticeHavePay { get; set; }

        /// <summary>
        /// 文件删除后通知
        /// </summary>
        public string NoticeFileDeleted { get; set; }

        /// <summary>
        /// 延时扫码启用
        /// </summary>
        public bool EnablePhotoDelay { get; set; } = false;

        /// <summary>
        /// 延时扫码启用时间
        /// </summary>
        public DateTime PhotoDelayTime { get; set; } = DateTime.Now.AddHours(1);

        /// <summary>
        /// 默认为False，如果为true，则是管理员设置的通知。普通用户设置的通知优先于管理员的通知
        /// </summary>
        public bool IsDefault { get; set; }
    }
}