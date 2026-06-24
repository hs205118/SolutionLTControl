
//2012 12 23 写文件加锁
using LTCore;
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;
namespace LTBLL.Utils
{
    public class LogWriter
    {
        private static List<string> logList = new List<string>();
        private static readonly object logLock = new object();
        private static Thread td;

        private static string LogPath
        {
            get
            {
                return System.IO.Path.Combine(Config.LogDir, TimePath);
            }
        }
        /// <summary>
        /// 以时间作为文件名
        /// </summary>
        public static string TimePath
        {
            get
            {
                return string.Format("{0}.log", DateTime.Now.ToLocalTime().ToString("yyyyMMdd"));
            }
        }
        private static bool IsRunning;
        public static void W(string msg)
        {
            Write(string.Format("[{0}] --{1}-- {2}", DateTime.Now.ToLocalTime().ToString(), "INFO", msg));
        }
        public static void W(EnumMessageType logType, string msg)
        {
            Write(string.Format("[{0}] --{1}-- {2}", DateTime.Now.ToLocalTime().ToString(), logType.ToString(), msg));
        }

        private static void Write(string line)
        {
            if (td == null || !td.IsAlive)
            {
                AppendLines(new[] { line });
                return;
            }

            lock (logLock)
            {
                logList.Add(line);
            }
        }


        public static void StartRecoder()
        {
            IsRunning = true;

            td = new Thread(new ThreadStart(() =>
            {
                while (IsRunning)
                {
                    bool isShoudSleep = true;
                    lock (logLock)
                    {
                        if (logList.Count != 0)
                            isShoudSleep = false;
                    }
                    if (isShoudSleep)//
                    {
                        Thread.Sleep(1000);
                    }
                    else
                    {
                        List<string> tmpBuffer;
                        lock (logLock) //获取数据
                        {
                            tmpBuffer = logList;
                            logList = new List<string>();//构建新列表
                        }
                        AppendLines(tmpBuffer);
                        
                    }
                }
            }));
            td.IsBackground = true;
            td.Start();
        }
        public static void StopRecoder()
        {
            IsRunning = false;
            if (td != null && td.IsAlive)
            {
                td.Join();
            }
            List<string> tmpBuffer;
            lock (logLock)
            {
                tmpBuffer = logList;
                logList = new List<string>();
            }
            AppendLines(tmpBuffer);
        }

        private static void AppendLines(IEnumerable<string> lines)
        {
            StringBuilder sbr = new StringBuilder();
            foreach (var i in lines)
            {
                sbr.AppendLine(i);
            }
            if (sbr.Length == 0)
            {
                return;
            }

            try
            {
                Directory.CreateDirectory(Config.LogDir);
                File.AppendAllText(LogPath, sbr.ToString(), Encoding.UTF8);
            }
            catch(Exception)
            {
            }
        }
    }
}
