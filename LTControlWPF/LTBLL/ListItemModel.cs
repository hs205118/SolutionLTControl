using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;

namespace LTBLL
{
    public class ListItemModel
    {
        public DateTime Stime { get; set; }
        public string Com { get; set; }

        public string DevId { get; set; }

        public string DevName { get; set; }


        public string Material { get; set; }

        public string Value { get; set; }

        public string UnitName { get; set; }
    }
}
