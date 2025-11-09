using Newtonsoft.Json.Linq;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Xml.Linq;

namespace SolutionLTControlHelp
{
    public class TranslateCheck
    {
        private const string DartFilesPath = @"E:\Project\SolutionLTControl\solutionltcontrol\lib";
        private const string JsonFilePath = @"E:\Project\SolutionLTControl\solutionltcontrol\assets\languages\zh_CN.json";

        public class CheckResult
        {
            public List<string> MissingTranslations { get; set; } = new List<string>();
            public List<ChineseStringInfo> UntranslatedChineseStrings { get; set; } = new List<ChineseStringInfo>();
        }

        public class ChineseStringInfo
        {
            public string FilePath { get; set; }
            public int LineNumber { get; set; }
            public string Content { get; set; }
            public string Line { get; set; }
        }

        /// <summary>
        /// 执行翻译检查
        /// </summary>
        public CheckResult PerformCheck()
        {
            var result = new CheckResult();

            // 1. 获取所有翻译键
            var translationKeys = ExtractTranslationKeys();

            // 2. 加载 JSON 文件中的翻译
            var existingTranslations = LoadTranslationsFromJson();

            // 3. 查找缺失的翻译
            result.MissingTranslations = translationKeys
                .Where(key => !existingTranslations.Contains(key))
                .OrderBy(key => key)
                .ToList();

            // 4. 查找未翻译的中文字符串
            result.UntranslatedChineseStrings = FindUntranslatedChineseStrings();

            return result;
        }

        /// <summary>
        /// 从所有 .dart 文件中提取翻译键
        /// </summary>
        private HashSet<string> ExtractTranslationKeys()
        {
            var keys = new HashSet<string>();
            var dartFiles = Directory.GetFiles(DartFilesPath, "*.dart", SearchOption.AllDirectories);

            // 匹配 .translate('xxx') 或 .translate("xxx")
            var translatePattern = @"\.translate\(['""]([^'""]+)['""]\)";
            var regex = new Regex(translatePattern, RegexOptions.Compiled);

            foreach (var file in dartFiles)
            {
                try
                {
                    var content = File.ReadAllText(file, Encoding.UTF8);
                    var matches = regex.Matches(content);

                    foreach (Match match in matches)
                    {
                        if (match.Groups.Count > 1)
                        {
                            keys.Add(match.Groups[1].Value);
                        }
                    }
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"读取文件失败 {file}: {ex.Message}");
                }
            }

            return keys;
        }

        /// <summary>
        /// 从 JSON 文件加载已有的翻译键
        /// </summary>
        private HashSet<string> LoadTranslationsFromJson()
        {
            var keys = new HashSet<string>();

            if (!File.Exists(JsonFilePath))
            {
                Console.WriteLine($"JSON 文件不存在: {JsonFilePath}");
                return keys;
            }

            try
            {
                var jsonContent = File.ReadAllText(JsonFilePath, Encoding.UTF8);
                var jsonObject = JObject.Parse(jsonContent);

                foreach (var property in jsonObject.Properties())
                {
                    keys.Add(property.Name);
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine($"解析 JSON 文件失败: {ex.Message}");
            }

            return keys;
        }

        /// <summary>
        /// 查找所有包含中文的字符串（排除 debugPrint 中的）
        /// </summary>
        private List<ChineseStringInfo> FindUntranslatedChineseStrings()
        {
            var chineseStrings = new List<ChineseStringInfo>();
            var dartFiles = Directory.GetFiles(DartFilesPath, "*.dart", SearchOption.AllDirectories);

            // 匹配中文字符
            var chinesePattern = @"[\u4e00-\u9fa5]+";
            var chineseRegex = new Regex(chinesePattern, RegexOptions.Compiled);

            // 匹配字符串字面量（单引号或双引号）
            var stringPattern = @"(['""])(?:\\.|(?!\1).)*?\1";
            var stringRegex = new Regex(stringPattern, RegexOptions.Compiled);

            foreach (var file in dartFiles)
            {
                try
                {
                    if(file.Contains("scan_network_widget.dart"))
                    {
                        continue;
                    }
                    var lines = File.ReadAllLines(file, Encoding.UTF8);

                    for (int i = 0; i < lines.Length; i++)
                    {
                        var line = lines[i];

                        // 跳过 debugPrint 行
                        if (line.Contains("debugPrint"))
                        {
                            continue;
                        }
                        if (line.Contains("Log."))
                        {
                            continue;
                        }
                        if (line.Contains("DownloadBaseProvider."))
                        {
                            continue;
                        }
                        if (line.Contains("LanguageProvider."))
                        {
                            continue;
                        }
                        if (line.Contains("UpgradeLanguagePage."))
                        {
                            continue;
                        }
                        if (line.Contains("UpgradeLanguagePage."))
                        {
                            continue;
                        }
                        if (line.Contains("LocationResult.failure"))
                        {
                            continue;
                        }
                        if (line.Contains("errorStr.contains('权限')"))
                        {
                            continue;
                        }
                        if (line.Contains("模拟测试地点"))
                        {
                            continue;
                        }
                        if (line.Contains("throw Exception"))
                        {
                            continue;
                        }
                        // 查找字符串字面量
                        var stringMatches = stringRegex.Matches(line);
                        foreach (Match stringMatch in stringMatches)
                        {
                            var stringContent = stringMatch.Value;

                            // 检查字符串中是否包含中文
                            if (chineseRegex.IsMatch(stringContent))
                            {
                                chineseStrings.Add(new ChineseStringInfo
                                {
                                    FilePath = file,
                                    LineNumber = i + 1,
                                    Content = stringContent,
                                    Line = line.Trim()
                                });
                            }
                        }
                    }
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"读取文件失败 {file}: {ex.Message}");
                }
            }

            return chineseStrings;
        }

        /// <summary>
        /// 生成检查报告
        /// </summary>
        public string GenerateReport(CheckResult result)
        {
            var sb = new StringBuilder();
            sb.AppendLine("=== 翻译检查报告 ===");
            sb.AppendLine($"生成时间: {DateTime.Now}");
            sb.AppendLine();

            // 缺失的翻译
            sb.AppendLine($"【缺失的翻译键】共 {result.MissingTranslations.Count} 个:");
            sb.AppendLine(new string('-', 50));
            foreach (var key in result.MissingTranslations)
            {
                sb.AppendLine($"  - {key}");
            }
            sb.AppendLine();

            // 未翻译的中文字符串
            sb.AppendLine($"【未翻译的中文字符串】共 {result.UntranslatedChineseStrings.Count} 个:");
            sb.AppendLine(new string('-', 50));
            foreach (var item in result.UntranslatedChineseStrings)
            {
                sb.AppendLine($"文件: {item.FilePath}");
                sb.AppendLine($"行号: {item.LineNumber}");
                sb.AppendLine($"内容: {item.Content}");
                sb.AppendLine($"完整行: {item.Line}");
                sb.AppendLine();
            }

            return sb.ToString();
        }

        /// <summary>
        /// 将报告保存到文件
        /// </summary>
        public void SaveReportToFile(string report, string outputPath)
        {
            try
            {
                File.WriteAllText(outputPath, report, Encoding.UTF8);
                Console.WriteLine($"报告已保存到: {outputPath}");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"保存报告失败: {ex.Message}");
            }
        }
    }
}