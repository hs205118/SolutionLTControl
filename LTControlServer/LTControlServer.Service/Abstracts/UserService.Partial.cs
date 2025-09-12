
/*******************************************************************************
* Copyright (C)  LTControlServer.Com
* 
* Author: dj.wong
* Create Date: 08/02/2017 10:25:41
* Description: Automated building by service@LTControlServer.com 
* 
* Revision History:
* Date         Author               Description
*
*********************************************************************************/

using System;
using System.Collections.Generic;
using System.Data.Entity.Migrations;
using System.Linq;
using System.Linq.Expressions;
using EntityFramework.Extensions;
using AutoMapper;
using LTControlServer.Core;
using LTControlServer.Core.Extentions;
using LTControlServer.Entity;
using LTControlServer.Service.Dto;
using Mehdime.Entity;

namespace LTControlServer.Service.Abstracts
{ 
	/// <summary>
    /// User业务契约
    /// </summary>
    public partial class UserService : ServiceBaseCommon<UserEntity, UserDto>, IDependency, IUserService
    {
    } 
}
