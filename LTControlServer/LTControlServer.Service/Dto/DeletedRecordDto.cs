using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class DeletedRecordDto : DataBaseRecordDto
    {
        public string RecordUid { get; set; }

        public string TableName { get; set; }
    }
}
