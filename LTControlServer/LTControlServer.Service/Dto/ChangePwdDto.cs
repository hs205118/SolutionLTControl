using System;
using System.Collections.Generic;
using System.ComponentModel.DataAnnotations;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class ChangePwdDto : BaseDto
    {
        [Display(Name = "账户名")]
        public string Name { get; set; }

        [DataType(DataType.Password)]
        [Display(Name = "原始密码")]
        public string OrigPassword { get; set; }

        [DataType(DataType.Password)]
        [Display(Name = "密码")]
        public string Password { get; set; }
        [DataType(DataType.Password)]
        [Display(Name = "重复密码")]
        [Compare("Password")]
        public string ConFirmPassword { get; set; }
    }
}
