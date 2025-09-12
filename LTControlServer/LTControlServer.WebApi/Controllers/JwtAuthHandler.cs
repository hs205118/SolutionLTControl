using LTControlServer.WebApi.Helpers;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using System.Web;

namespace LTControlServer.WebApi.Controllers
{
    /// <summary>
    /// 
    /// </summary>
    public class JwtAuthHandler : DelegatingHandler
    {
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            if (request.Headers.Authorization != null && request.Headers.Authorization.Scheme == "Bearer")
            {
                var token = request.Headers.Authorization.Parameter;
                var principal = JwtHelper.ValidateToken(token);

                if (principal != null)
                {
                    Thread.CurrentPrincipal = principal;
                    if (request.GetRequestContext() != null)
                    {
                        request.GetRequestContext().Principal = principal;
                    }
                }
                else
                {
                    return request.CreateResponse(HttpStatusCode.Unauthorized, "无效的Token");
                }
            }

            return await base.SendAsync(request, cancellationToken);
        }
    }
}