using Dm.util;
using LTBLL.Utils;
using LTCore;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading;

namespace LTBLL
{
    /// <summary>
    /// 如果想利用Notepad++搜索中文，正则表达式：
    /// [\x{4e00}-\x{9fff}]+
    /// </summary>
    public class LocalizationManager : INotifyPropertyChanged
    {
        private static LocalizationManager _instance = new();
        public static LocalizationManager Instance => _instance;

        private static Dictionary<string, string> _translations = new();

        public event PropertyChangedEventHandler? PropertyChanged;

        private LocalizationManager() { }

        public void LoadLanguageList(ObservableCollection<LanguageItem> LanguageItems)
        {
            var strDir = Config.LanguageDir();
            if (!Directory.Exists(strDir))
                Directory.CreateDirectory(strDir);

            var vFiles = Directory.GetFiles(strDir, "*.json");
            if (vFiles.Length <= 0)
            {
                string defaultFile = Path.Combine(strDir, "lang_zh_中文.json");
                File.WriteAllText(defaultFile, "{}", System.Text.Encoding.UTF8);
                vFiles = new[] { defaultFile };
            }
            foreach (var vFile in vFiles)
            {
                string curItem = Path.GetFileNameWithoutExtension(vFile);
                int nPosIndex1 = curItem.IndexOf('_');
                if (nPosIndex1 <= 0)
                {
                    return;
                }
                int nPosIndex2 = curItem.IndexOf('_', nPosIndex1 + 1);
                if (nPosIndex2 <= 0)
                {
                    return;
                }
                string strCode = curItem.Substring(nPosIndex1 + 1, nPosIndex2 - nPosIndex1 - 1);
                string strDisplayName = curItem.Substring(nPosIndex2 + 1);

                LanguageItems.Add(new LanguageItem()
                {
                    Code = strCode,
                    DisplayName = strDisplayName
                });
            }
        }


        public void LoadLanguageAsync(LanguageItem langItem)
        {
            ApplyCulture(langItem);

            var strDir = Config.LanguageDir();
            var langCode = langItem.Code;

            var vFiles = Directory.GetFiles(strDir, "*.json");
            if (vFiles.Length <= 0)
            {
                throw new Exception("请确保有语言对应文件");
            }
            string strJsonPath = "";
            foreach (var vFile in vFiles)
            {
                string strName = Path.GetFileNameWithoutExtension(vFile);
                if (strName.Contains("_" + langCode + "_"))
                {
                    strJsonPath = vFile;
                    break;
                }
            }

            if (strJsonPath == "")
            {
                strJsonPath = vFiles[0];
            }

            var json = File.ReadAllText(strJsonPath);
            _translations = Newtonsoft.Json.JsonConvert.DeserializeObject<Dictionary<string, string>>(json)
                            ?? new Dictionary<string, string>();

            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(null));
        }

        private static void ApplyCulture(LanguageItem langItem)
        {
            try
            {
                var cultureName = langItem.Code switch
                {
                    "zh" => "zh-CN",
                    "en" => "en-US",
                    _ when !string.IsNullOrWhiteSpace(langItem.Code) => langItem.Code,
                    _ => CultureInfo.CurrentCulture.Name
                };
                var culture = CultureInfo.GetCultureInfo(cultureName);
                CultureInfo.DefaultThreadCurrentCulture = culture;
                CultureInfo.DefaultThreadCurrentUICulture = culture;
                Thread.CurrentThread.CurrentCulture = culture;
                Thread.CurrentThread.CurrentUICulture = culture;
            }
            catch
            {
            }
        }

        public string Translate(string key)
        {
            if (_translations.Count <= 0)
                return key;

            var sepIndex = key.IndexOf(LogFormat.ArgSeparator);
            if (sepIndex >= 0)
            {
                var templateKey = key[..sepIndex];
                var args = ParseFormatArgs(key, sepIndex);
                return Translate(templateKey, args);
            }

            if (_translations.TryGetValue(key, out var value))
                return value;

            AppendTempLog(key);
            return key;
        }

        public string Translate(string key, params object?[] args)
        {
            if (_translations.Count <= 0)
                return key;

            if (!_translations.TryGetValue(key, out var template) || string.IsNullOrEmpty(template))
            {
                AppendTempLog(key);
                template = key;
            }

            if (args == null || args.Length == 0)
                return template;

            try
            {
                return string.Format(CultureInfo.CurrentUICulture, template, args);
            }
            catch (FormatException)
            {
                return template;
            }
        }

        public string Format(string key, params object?[] args) => Translate(key, args);

        public string this[string key] => Translate(key);

        private static object?[] ParseFormatArgs(string encoded, int keyLength)
        {
            if (keyLength >= encoded.Length - 1)
                return Array.Empty<object?>();

            var parts = encoded[(keyLength + 1)..].Split(LogFormat.ArgSeparator);
            return parts.Select(p => (object?)p).ToArray();
        }

        private void AppendTempLog(string message)
        {
#if DEBUG
            try
            {
                string logPath = Path.Combine(AppContext.BaseDirectory, "未翻译.txt");
                File.AppendAllText(logPath, $"  \"{message}\": \"{message}\",{Environment.NewLine}");
            }
            catch
            {
            }
#endif
        }

    }
}
