using System.Web.Mvc;

namespace LTControlServer.Web.Controllers
{
    /// <summary>
    /// error
    /// </summary>
    public class ErrorController : Controller
    {
        // GET: NotFound
        public ActionResult NotFound()
        {
            return View();
        }
    }
}