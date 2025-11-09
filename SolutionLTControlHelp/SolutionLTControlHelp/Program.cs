using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace SolutionLTControlHelp
{
    internal class Program
    {
        static void Main(string[] args)
        {
            var checker = new TranslateCheck();
            var result = checker.PerformCheck();
            var report = checker.GenerateReport(result);
            Console.WriteLine(report);
            checker.SaveReportToFile(report, "translation_check_report.txt");
        }
    }
}
