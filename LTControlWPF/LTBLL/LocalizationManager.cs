using Dm.util;
using LTBLL.Utils;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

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

        public event PropertyChangedEventHandler PropertyChanged;

        private LocalizationManager() { }

        public void LoadLanguageList(ObservableCollection<LanguageItem> LanguageItems)
        {
            var strDir = Config.LanguageDir();
            if (!Directory.Exists(strDir))
                Directory.CreateDirectory(strDir);

            var vFiles = Directory.GetFiles(strDir, "*.json");
            if (vFiles.Length <= 0)
            {
                // Create a default Chinese language file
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
            var strDir = Config.LanguageDir();
            var path = strDir;
            var langCode = langItem.Code;

            //先获取对应的文件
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

            if(strJsonPath == "")
            {
                //默认选择第一个
                strJsonPath = vFiles[0];
            }

            var json = File.ReadAllText(strJsonPath);
            _translations = Newtonsoft.Json.JsonConvert.DeserializeObject<Dictionary<string, string>>(json)
                            ?? new Dictionary<string, string>();

            // 通知所有绑定刷新
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(null));
        }
        public string Translate(string key)
        {
            if(_translations.Count <= 0)
            {
                return key;
            }

            if(_translations.TryGetValue(key, out var value))
            {
                return value;
            }
            //return key;
            //规定有些文本可以进行替换 就是 ||
            int nStartPos = key.IndexOf('|');
            if (nStartPos < 0)
            {
                AppendTempLog(key);
                return key;
            }
            int nEndPos = key.IndexOf("|",nStartPos + 1);
            if (nEndPos < 0)
            {
                AppendTempLog(key);
                return key;
            }
            string strSub = key.Substring(nStartPos, nEndPos - nStartPos + 1);
            if (_translations.TryGetValue(strSub, out var valueSub))
            {
                return key.Replace(strSub,valueSub);
            }
            AppendTempLog(key);
            return key;
        }
        public string this[string key] => Translate(key);


        private void AppendTempLog(string message)
        {
#if DEBUG
            try
            {
                string logPath = Path.Combine(AppContext.BaseDirectory, "未翻译.txt");
                File.AppendAllText(logPath, $"  \"{message}\": \"{message}\",{Environment.NewLine}");
            }
            catch (Exception ex)
            {
            }
#endif
        }

    }
}
