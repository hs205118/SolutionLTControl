using LTControlServer.Core;
using LTControlServer.Entity;
using LTControlServer.Service.Dto;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Abstracts
{
    public class DataCollectionClassificationService : ServiceBaseCommon<DataCollectionClassificationEntity, DataCollectionClassificationDto>, IDependency, IDataCollectionClassificationService
    {
    }
}
