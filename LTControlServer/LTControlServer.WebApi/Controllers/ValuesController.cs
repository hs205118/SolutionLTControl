using LTControlServer.WebApi.Core;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Web.Http;

namespace LTControlServer.WebApi.Controllers
{
    public class ValuesController : ApiController
    {
        // GET api/values
        [HiddenApi]
        public IEnumerable<string> Get()
        {
            return new string[] { "value1", "value2" };
        }

        // GET api/values/5
        [HiddenApi]
        public string Get(int id)
        {
            return "value";
        }

        // POST api/values
        [HiddenApi]
        public void Post([FromBody]string value)
        {
        }

        // PUT api/values/5
        [HiddenApi]
        public void Put(int id, [FromBody]string value)
        {
        }

        // DELETE api/values/5
        [HiddenApi]
        public void Delete(int id)
        {
        }
    }
}
