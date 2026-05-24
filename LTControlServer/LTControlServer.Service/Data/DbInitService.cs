/*******************************************************************************
* Copyright (C) LTControlServer.Com
* 
* Author: dj.wong
* Create Date: 09/04/2015 11:47:14
* Description: Automated building by service@LTControlServer.com 
* 
* Revision History:
* Date         Author               Description
*
*********************************************************************************/
using System;
using System.IO;
using LTControlServer.Data;

namespace LTControlServer.Service.Data
{
    /// <summary>
    /// 数据初始化
    /// </summary>
    public class DbInitService
    {
        /// <summary>
        /// 数据初始化
        /// </summary>
        public static void Init()
        {
            InitData.Init();
        }

        /// <summary>
        /// 启动时执行迁移并写入错误日志（部署排障用）
        /// </summary>
        public static void WarmUp(string appDataPath)
        {
            try
            {
                using (var ctx = new LTControlServerContext())
                {
                    ctx.Database.Initialize(false);
                }
            }
            catch (Exception ex)
            {
                if (string.IsNullOrEmpty(appDataPath))
                {
                    return;
                }

                Directory.CreateDirectory(appDataPath);
                File.WriteAllText(Path.Combine(appDataPath, "startup-error.txt"), ex.ToString());
            }
        }
    }
}
