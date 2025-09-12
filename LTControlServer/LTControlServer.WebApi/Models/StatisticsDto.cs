using LTControlServer.Service.Dto;
using LTControlServer.WebApi.Controllers;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace LTControlServer.WebApi.Models
{
    public class StatisticsDto
    {
        public string AppId { get; set; }
        public string Token { get; set; }
        public long TimeStamp { get; set; }

        public string TagId { get; set; }
        public List<StatisticsRecordDetailDto> Records { get; set; }

        public StatisticsDto()
        {
            AppId = "";
            Token = "";
            TimeStamp = 0;
            TagId = "";
            Records = new List<StatisticsRecordDetailDto>();
        }
    }

    public class StatisticsRecordDetailDto
    {
        public string RecordTimeYMD { get; set; }
        /// <summary>
        /// 统计的内容
        /// </summary>
        public string RecordContent { get; set; }

        public StatisticsRecordDetailDto()
        {
            RecordTimeYMD = "";
            RecordContent = "";
        }
    }


    #region 统计类型
    /// <summary>
    /// 客户端请求的数据类型
    /// </summary>
    public class StatisticsTypeQueryRequestDto: BaseRequestDto
    {
        
    }

    /// <summary>
    /// 返回给客户端的统计类型
    /// </summary>
    public class StatisticsTypeQueryResponseDto
    {
        /// <summary>
        /// 类型ID，后面将根据这个ID客户端来查询对应类型的分类
        /// </summary>
        public string TagId { get; set; }
        /// <summary>
        /// 类型名字
        /// </summary>
        public string Name { get; set; }
    }
    #endregion

    #region 统计记录
    /// <summary>
    /// 客户端请求的数据类型
    /// </summary>
    public class StatisticsRecordQueryRequestDto
    {
        /// <summary>
        /// 登录的账号
        /// </summary>
        public string AppId { get; set; }
        /// <summary>
        /// 一个md5值，具体计算方式： md5(AppId + md5(AppPwd) + TimeStamp.ToString())
        /// eg: md5(admin+md5(123456)+1623164849) = md5(admine10adc3949ba59abbe56e057f20f883e1623164849)
        /// = 7b9fda40c84046f5fd388cbec7ceab8d    注意，里面的+号忽略
        /// </summary>
        public string Token { get; set; }
        /// <summary>
        /// 当前系统的TimeStamp，考虑到可能本地电脑与服务器的时差较大，可以通过GetTimeStamp接口获取
        /// </summary>
        public long TimeStamp { get; set; }
        /// <summary>
        /// 在TypeQuery查询接口种获取的具体的统计类型
        /// </summary>
        public string TagId { get; set; }
        /// <summary>
        /// 查询的开始时间
        /// </summary>
        public string StartTime { get; set; }
        /// <summary>
        /// 查询的结束时间
        /// </summary>
        public string EndTime { get; set; }
    }

    /// <summary>
    /// 返回给客户端的统计类型
    /// </summary>
    public class StatisticsRecordQueryResponseDto
    {
        /// <summary>
        /// 记录的时间 年月日
        /// </summary>
        public string RecordTimeYMD { get; set; }
        /// <summary>
        /// 记录的具体内容
        /// </summary>
        public string RecordContent { get; set; }
    }
    #endregion
}