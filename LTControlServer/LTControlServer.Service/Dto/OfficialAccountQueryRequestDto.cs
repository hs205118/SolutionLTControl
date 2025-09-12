using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{


    public class OfficialAccountQueryRequestDto : BaseRequestDto
    {
        public string QueryTime { get; set; }
    }
}
