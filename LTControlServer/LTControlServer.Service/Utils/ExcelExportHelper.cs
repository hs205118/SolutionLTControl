using System.Collections.Generic;
using System.IO;
using System.Text;

namespace LTControlServer.Service.Utils
{
    /// <summary>
    /// Excel导出辅助类（CSV格式，Excel兼容）
    /// </summary>
    public static class ExcelExportHelper
    {
        /// <summary>
        /// 将数据导出为CSV格式的字节数组（UTF-8 with BOM，Excel可直接打开）
        /// </summary>
        /// <param name="headers">表头列名</param>
        /// <param name="rows">数据行（每行为字符串数组）</param>
        /// <returns>CSV文件的字节数组</returns>
        public static byte[] ExportToCsv(string[] headers, List<string[]> rows)
        {
            using (var ms = new MemoryStream())
            {
                // 写入BOM，确保Excel正确识别UTF-8编码（支持中文）
                byte[] bom = new byte[] { 0xEF, 0xBB, 0xBF };
                ms.Write(bom, 0, bom.Length);

                using (var writer = new StreamWriter(ms, new UTF8Encoding(false), 1024, true))
                {
                    // 写入表头
                    if (headers != null && headers.Length > 0)
                    {
                        writer.WriteLine(BuildCsvLine(headers));
                    }

                    // 写入数据行
                    if (rows != null)
                    {
                        foreach (var row in rows)
                        {
                            writer.WriteLine(BuildCsvLine(row));
                        }
                    }

                    writer.Flush();
                }

                return ms.ToArray();
            }
        }

        /// <summary>
        /// 构建CSV行，处理特殊字符转义
        /// </summary>
        private static string BuildCsvLine(string[] fields)
        {
            if (fields == null || fields.Length == 0)
                return string.Empty;

            var sb = new StringBuilder();
            for (int i = 0; i < fields.Length; i++)
            {
                if (i > 0)
                    sb.Append(",");

                string field = fields[i] ?? string.Empty;

                // 如果字段包含逗号、双引号或换行符，需要用双引号包裹
                if (field.Contains(",") || field.Contains("\"") || field.Contains("\n") || field.Contains("\r"))
                {
                    // 双引号转义为两个双引号
                    field = field.Replace("\"", "\"\"");
                    sb.Append("\"");
                    sb.Append(field);
                    sb.Append("\"");
                }
                else
                {
                    sb.Append(field);
                }
            }

            return sb.ToString();
        }
    }
}
