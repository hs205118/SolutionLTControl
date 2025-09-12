
/*******************************************************************************
* Copyright (C)  LTControlServer.Com
* 
* Author: dj.wong
* Create Date: 08/02/2017 10:25:41
* Description: Automated building by service@LTControlServer.com 
* 
* Revision History:
* Date         Author               Description
* 2017-08-02   dj.wong              optimization
*********************************************************************************/

using System;
using System.Collections.Generic;
using System.Linq.Expressions;
using LTControlServer.Service.Dto;

namespace LTControlServer.Service.Abstracts
{ 
	/// <summary>
    /// EmailReceiver业务契约
    /// </summary>
    public partial interface IEmailReceiverService : IServiceBaseCommon<EmailReceiverDto>
    {
    } 
}
