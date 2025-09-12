using AutoMapper;
using EntityFramework.Extensions;
using Mehdime.Entity;
using LTControlServer.Core;
using LTControlServer.Core.Extentions;
using LTControlServer.Entity;
using LTControlServer.Service.Abstracts;
using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.Data.Entity.Migrations;
using System.Linq;
using System.Linq.Expressions;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Abstracts
{
    public class AppService : ServiceBaseCommon<AppEntity, AppDto>, IDependency, IAppService
    {
    }
}
