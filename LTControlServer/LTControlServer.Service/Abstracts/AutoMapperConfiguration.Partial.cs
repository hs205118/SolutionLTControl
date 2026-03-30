

/*******************************************************************************
* Copyright (C)  LTControlServer.Com
* 
* Author: dj.wong
* Create Date: 2015/8/7 11:12:12
* Description: Automated building by service@LTControlServer.com 
* 
* Revision History:
* Date         Author               Description
*
*********************************************************************************/

using AutoMapper;
using LTControlServer.Entity;
using LTControlServer.Service.Dto;

namespace LTControlServer.Service
{
    /// <summary>
    /// AutoMapper 配置
    /// </summary>
    public partial class AutoMapperConfiguration
    {
        /// <summary>
        /// 配置AutoMapper
        /// </summary>
        public static void Config()
        {
            Mapper.CreateMap<EmailPoolEntity, EmailPoolDto>();
			Mapper.CreateMap<EmailPoolDto, EmailPoolEntity>();
			Mapper.CreateMap<EmailReceiverEntity, EmailReceiverDto>();
			Mapper.CreateMap<EmailReceiverDto, EmailReceiverEntity>();
			Mapper.CreateMap<LoginLogEntity, LoginLogDto>();
			Mapper.CreateMap<LoginLogDto, LoginLogEntity>();
			Mapper.CreateMap<MenuEntity, MenuDto>();
			Mapper.CreateMap<MenuDto, MenuEntity>();
			Mapper.CreateMap<PageViewEntity, PageViewDto>();
			Mapper.CreateMap<PageViewDto, PageViewEntity>();
			Mapper.CreateMap<RoleEntity, RoleDto>();
			Mapper.CreateMap<RoleDto, RoleEntity>();
			Mapper.CreateMap<RoleMenuEntity, RoleMenuDto>();
			Mapper.CreateMap<RoleMenuDto, RoleMenuEntity>();
			Mapper.CreateMap<UserEntity, UserDto>();
			Mapper.CreateMap<UserDto, UserEntity>();
			Mapper.CreateMap<UserRoleEntity, UserRoleDto>();
			Mapper.CreateMap<UserRoleDto, UserRoleEntity>();

            Mapper.CreateMap<AppEntity, AppDto>();
            Mapper.CreateMap<AppDto, AppEntity>();

            Mapper.CreateMap<LanguageEntity, LanguageDto>();
            Mapper.CreateMap<LanguageDto, LanguageEntity>();

            Mapper.CreateMap<SettingConfigEntity, SettingConfigDto>();
            Mapper.CreateMap<SettingConfigDto, SettingConfigEntity>();

            Mapper.CreateMap<DataCollectionRecordEntity, DataCollectionRecordDto>();
            Mapper.CreateMap<DataCollectionRecordDto, DataCollectionRecordEntity>();

            Mapper.CreateMap<DataCollectionPacketEntity, DataCollectionPacketDto>();
            Mapper.CreateMap<DataCollectionPacketDto, DataCollectionPacketEntity>();

            Mapper.CreateMap<RawDataCollectionRecordEntity, RawDataCollectionRecordDto>();
            Mapper.CreateMap<RawDataCollectionRecordDto, RawDataCollectionRecordEntity>();

            Mapper.CreateMap<RawDataCollectionPacketEntity, RawDataCollectionPacketDto>();
            Mapper.CreateMap<RawDataCollectionPacketDto, RawDataCollectionPacketEntity>();

            Mapper.CreateMap<DataInspectionRecordEntity, DataInspectionRecordDto>();
            Mapper.CreateMap<DataInspectionRecordDto, DataInspectionRecordEntity>();

            Mapper.CreateMap<DataInspectionPointEntity, DataInspectionPointDto>();
            Mapper.CreateMap<DataInspectionPointDto, DataInspectionPointEntity>();

            Mapper.CreateMap<DataInspectionPacketEntity, DataInspectionPacketDto>();
            Mapper.CreateMap<DataInspectionPacketDto, DataInspectionPacketEntity>();

            Mapper.CreateMap<SyncLogEntity, SyncLogDto>();
            Mapper.CreateMap<SyncLogDto, SyncLogEntity>();

            // 修改时间：2026-03-30  修改原因：新增错误日志实体的AutoMapper映射
            Mapper.CreateMap<ErrorLogEntity, ErrorLogDto>();
            Mapper.CreateMap<ErrorLogDto, ErrorLogEntity>();
        }
    }
}
