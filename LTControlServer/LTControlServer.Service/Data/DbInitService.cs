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
    }
}
