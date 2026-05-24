using LTCore.Model;
using LTCore.SerialListener;
using System.IO.Ports;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace LTCore
{
    public class Manage : CoreBase
    {
        /// <summary>
        /// 设备插拔
        /// </summary>
        protected Func<ModelPortInsertRemovParam, bool> _FuncPortInsertRemove { get; set; }
        /// <summary>
        /// 收到数据
        /// </summary>
        protected Func<ModelNewDataParam, bool> _FuncDataRecv { get; set; }

        internal ISerialPortMonitor _Monitor {  get; set; }


        internal List<SerialPortManager> _ListConnectDevice { get; set; } = new List<SerialPortManager>();

        internal object _LockListConnectDevice = new object();

        internal ModelStartParam _StartParam { get; set; } = new ModelStartParam();

        protected static object _ConnectFinishLock= new object();
        
        protected bool _IsPause {  get; set; } = false;

        #region 构造函数
        /// <summary>
        /// 构造函数
        /// </summary>
        /// <param name="funcPortInsertRemove">串口插拔事件</param>
        /// <param name="funcDataRecv">串口收到数据</param>
        /// <param name="actionMessage">日志</param>
        public Manage(Func<ModelPortInsertRemovParam, bool> funcPortInsertRemove
            , Func<ModelNewDataParam, bool> funcDataRecv
            , Action<EnumMessageType, string> actionMessage)
            : base(actionMessage)
        {
            _Monitor = new PollingSerialPortMonitor(actionMessage);// WmiSerialPortMonitor(actionMessage); 
            _Monitor.PortInserted += MonitorPortInserted;
            _Monitor.PortRemoved += MonitorPortRemoved;
            _FuncPortInsertRemove = funcPortInsertRemove;
            _FuncDataRecv = funcDataRecv;
        }
        #endregion

        #region Start
        /// <summary>
        /// 启动程序去处理
        /// </summary>
        /// <param name="strStartParamFilePath">相关的一些设置参数 文件路径</param>
        /// <param name="actionScanFinish">程序启动就会去自动扫描可以连接的设备，所有设备扫描完之后，会回调这个函数</param>
        /// <returns>启动成功返回true，否则返回false</returns>
        public bool Start(string strStartParamFilePath, Action actionScanFinish)
        {
            return false;
            //try
            //{
            //    if (!File.Exists(strStartParamFilePath))
            //    {
            //        return false;
            //    }
            //    string strRead = File.ReadAllText(strStartParamFilePath);
               
            //    var startParam = JsonSerializer.Deserialize<ModelStartParam>(strStartParamFilePath);
            //    return Start(startParam, actionScanFinish);
            //}
            //catch(Exception ex)
            //{
            //    ActionError(ex.Message);
            //    return false;
            //}
            
        }

        /// <summary>
        /// 启动程序去处理
        /// </summary>
        /// <param name="startParam">相关的一些设置参数</param>
        /// <param name="funcStop">如果返回true表示结束扫描</param>
        /// <param name="actionScanFinish">程序启动就会去自动扫描可以连接的设备，所有设备扫描完之后，会回调这个函数</param>
        /// <returns></returns>
        public bool Start(ModelStartParam startParam
            , Func<bool> funcStop
            , Action actionScanFinish)
        {
            _StartParam = startParam;
            _Monitor.Start();

            //然后去执行一次扫描
            ScanAagain(funcStop,actionScanFinish);
            return true;
        }
        #endregion

        #region 执行一次扫描
        /// <summary>
        /// 执行一次扫描
        /// </summary>
        /// <param name="funcStop">如果返回true表示结束扫描</param>
        /// <param name="actionScanFinish">所有设备扫描完成之后，会回调这个函数通知应用</param>
        /// <exception cref="Exception">必须要注册这个扫描完成后的函数</exception>
        public void ScanAagain(Func<bool> funcStop,Action actionScanFinish)
        {
            if (actionScanFinish == null)
            {
                throw new Exception("ScanAagain 必须注册扫描结束的回调函数");
            }
            var currentPorts = SerialPort.GetPortNames();
            if (currentPorts.Count() <= 0)
            {
                //一个端口都没有
                actionScanFinish();
                return;
            }
            ConnectPort(currentPorts.ToList(), true, actionScanFinish, funcStop);
        }
        #endregion

        #region 执行手动连接
        /// <summary>
        /// 执行手动连接
        /// </summary>
        /// <param name="strPortName">端口名： COM1</param>
        /// <param name="nBaudRate">波特率：9600</param>
        /// <param name="funcStop">应用层是否结束：true：表示不再等待直接结束，false：表示一直等待成功</param>
        /// <param name="actionFinish">扫描完成（成功或者用户点击了取消）,true：表示连接成功，false：连接失败</param>
        public void ManualConnect(string strPortName, int nBaudRate
            ,Func<bool> funcStop
            , Action<bool> actionConnectFinish)
        {
            //最大等待时间设置为0
            //用于表示不结束等待一直到用户点击结束
            ConnectPort(new List<string>() { strPortName }, false, null
                , funcStop, new List<int>() { nBaudRate }
                , actionConnectFinish
                ,0
                );
        }
        #endregion

        #region 程序暂停和继续
        /// <summary>
        /// 暂停
        /// </summary>
        public void Pause()
        {
            _IsPause = true;
        }

        /// <summary>
        /// 继续
        /// </summary>
        public void Continue()
        {
            _IsPause = false;
        }
        #endregion

        #region 发送数据
        /// <summary>
        /// 发送数据前先校验格式
        /// </summary>
        /// <param name="strSendData"></param>
        /// <param name="strError">如果无效，返回的字符串</param>
        /// <returns>true：有效  false:无效</returns>
        public static bool VerifyData(string strSendData, ref string strError)
        {
            if(string.IsNullOrEmpty(strSendData))
            {
                strError = "请输入要发送的数据";
                return false;
            }
            var vData = SplitData(strSendData);
            if (vData == null || vData.Length <= 0)
            {
                strError = "格式错误";
                return false;
            }
            return true;
        }

        /// <summary>
        /// 发送数据到指定端口
        /// </summary>
        /// <param name="strPotName">端口</param>
        /// <param name="baudRate">波特率</param>
        /// <param name="data">要发送的满足格式的字符串</param>
        /// <param name="actionSendFinish">发送完成回调函数</param>
        /// <returns></returns>
        public string SendData(string strPotName,
            int baudRate,
            string data
            ,Action<bool,string> actionSendFinish)
        {
            var vData = SplitData(data);
            if (vData == null || vData.Length <= 0)
            {
                actionSendFinish(false,"格式错误");
                return "格式错误";
            }
            
            try
            {
                lock (_LockListConnectDevice)
                {
                    string strResult = "";
                    //1. 如果是没有在管理对向种，或者没有连接的设备，直接连接并发送数
                    var vFindDevice = _ListConnectDevice.Find(s => s._PortName == strPotName);
                    if(vFindDevice == null
                        || vFindDevice._ConnectStatue != EnumSerialPortStatue.E_CONNECTED
                        )
                    {
                        //正在连接，也尝试发送下，应该会发送失败

                        //此处仍然锁住 _LockListConnectDevice
                        //确保这个时候有设备去执行connect操作
                        //相当于不在设备列表则直接发送
                        strResult = SendData(strPotName,baudRate,vData);
                    }
                    else
                    {
                        //2. 如果正在连接，已经连接的设备，则调用对象去发送数据
                        strResult = vFindDevice.SendData(vData);
                    }
                    bool bSuccess = strResult == "";
                    if(strResult == "")
                    {
                        strResult = "发送成功";
                    }
                    actionSendFinish(bSuccess, strResult);
                    return "";
                }
            }
            catch (Exception)
            {
                actionSendFinish(false, "发送失败");
            }

            return "";
        }
        #endregion

        #region 获取所有串口
        /// <summary>
        /// 获取所有串口
        /// </summary>
        /// <returns></returns>
        public List<string> GetPortList()
        {
            return SerialPort.GetPortNames().ToList();
        }
        #endregion

        public void UpdateOnePacketTimeSecond(int nOnePacketTimeSecond)
        {
            _StartParam.OnePacketTimeSecond = nOnePacketTimeSecond;
        }

        /// <summary>
        /// 释放指定串口连接（看板解除绑定时使用）
        /// </summary>
        public void ReleasePort(string portName)
        {
            if (string.IsNullOrWhiteSpace(portName))
            {
                return;
            }

            DisConnectPort(portName.Trim().ToUpperInvariant());
        }

        public bool Stop()
        {
            try
            {
                DisConnectAll();
                
            }
            catch(Exception ex)
            {
                
            }
            return true;
        }

        #region 连接多个端口
        /// <summary>
        /// 几种情况连接：
        /// 1. 第一次连接
        /// 2. 我暂停后，拔出了设备，又再次连接
        /// </summary>
        /// <param name="liPortName"></param>
        /// <param name="bIsScanConnect"></param>
        /// <param name="actionScanFinish"></param>
        /// <param name="actionConnectFinish">如果有这个，就表示每次都会去返回是否成功的消息</param>
        private void ConnectPort(List<string> liPortName
            , bool bIsScanConnect, Action? actionScanFinish = null
            , Func<bool> funcGetConnectStop = null
            , List<int> li波特率 = null
            , Action<bool> actionConnectFinish = null
            ,int nMaxWaitSecond = 10
            )
        {
            lock (_LockListConnectDevice)
            {
                #region 先创建N个对象，因为防止下面的scanFinish马上响应
                foreach (var portName in liPortName)
                {
                    //当暂停状态下，拔出设备，端口会改为 Disconnected
                    //所以，此处是用串口来识别（因为这个时候，没有其他信息可以用，只有串口号）
                    //会有一个问题就是有虚拟串口导致串口号重复
                    //当有虚拟串口COM3的时候，是可能存在真是设备串口号也是COM3
                    //但是这种情况没法避免
                    var vFind = _ListConnectDevice.Find(s => s._PortName == portName);
                    if (vFind == null)
                    {
                        //不管什么情况，创建一个对象去管理
                        //如果连接成功后，发现有历史记录，就继承历史记录里面的DeviceId
                        //然后释放旧的对象，并用新的去管理
                        #region 为这个端口创建连接对象
                        vFind = new SerialPortManager(
                            portName
                            , _FuncPortInsertRemove
                            , FuncDataRecv
                            , _ActionLog
                            , _StartParam.DeviceConfg)
                        { };
                        _ListConnectDevice.Add(vFind);
                        #endregion
                    }
                    vFind._IsScanConnect = bIsScanConnect;
                }
                #endregion

                #region 去做连接动作
                foreach (var portName in liPortName)
                {
                    var vFind = _ListConnectDevice.Find(s => s._PortName == portName);
                    //执行连接操作，不管操作结果
                    var cur波特率 = (li波特率 == null) ? _StartParam.DeviceConfg.BaudrateArry:li波特率;
                    vFind?.ConnectSync(cur波特率
                    , (byte curDeviceCode) =>
                    {
                        //这个设备连接如果成功了，则去继承有没有同一个设备的数据
                        lock (_LockListConnectDevice)
                        {
                            var vFindOldDevice = _ListConnectDevice.Find(s =>
                            s._DeviceCode == curDeviceCode && s._ConnectStatue == EnumSerialPortStatue.E_DISCONNECTED);
                            if (vFindOldDevice == null)
                            {
                                //没有历史数据，则直接返回
                                //设备不存在，需要往UI丢插入消息
                                return false;
                            }

                            ActionLog(vFind._PortName + ":找到了老的设备");

                            //把设备Id拿过来
                            vFind._DeviceId = vFindOldDevice._DeviceId;
                            //移除老的数据
                            _ListConnectDevice.Remove(vFindOldDevice);
                            //设备存在，不需要往UI丢插入消息
                            return true;
                        }
                    }
                    , (bool bConnectSuccess) =>
                    {
                        lock (_ConnectFinishLock)
                        {
                            #region 返回这个连接状态给调用者
                            if (actionConnectFinish != null)
                            {
                                actionConnectFinish(bConnectSuccess);
                            }
                            #endregion

                            if (actionScanFinish == null)
                            {
                                //如果为空表示不关心这个消息，不处理
                                return;
                            }
                            //如果所有的都连接完成了，则才调用这个actionScanFinish
                            foreach (var curConnection in _ListConnectDevice)
                            {
                                if (!curConnection._IsScanConnect)
                                {
                                    ActionLog(curConnection._PortName + ":不是扫描的不检测");
                                    continue;
                                }
                                if (curConnection._ConnectStatue == EnumSerialPortStatue.E_CONNECTING)
                                {
                                    //有正在连接的，则继续等待正在连接的这个连接完成
                                    ActionLog(curConnection._PortName + ":等待扫描完成");
                                    return;
                                }
                            }
                            ActionInfo("扫描完成");

                            //所有状态是连接成功或者连接失败的
                            actionScanFinish();
                        }

                    },
                    funcGetConnectStop
                    , nMaxWaitSecond
                    );
                }
                #endregion
            }
        }
        #endregion

        #region FuncDataRecv
        internal List<ModelPortPacketRecord> _ListPacketRecord = new List<ModelPortPacketRecord>();
        internal static object _LockListPacketRecord = new object();
        protected bool FuncDataRecv(ModelNewDataParam curPacekt)
        {
            if (_IsPause)
            {
                //如果是暂停状态，收到的所有数据包都丢弃
                return true;
            }
            //判断数据需要丢弃还是需要传递到UI
            lock (_LockListPacketRecord)
            {
                #region 判断要不要推送到应用层
                //找到对应上一个数据包
                var vFindRecord = _ListPacketRecord.Find(s => s.DeviceId == curPacekt.DeviceId);
                if (vFindRecord != null)
                {
                    //有这个记录了，则判断是不是超过对应时间了
                    var timeDiff = curPacekt.CreateTime - vFindRecord.LastSendDateTime;
                    if (timeDiff.TotalSeconds < _StartParam.OnePacketTimeSecond)
                    {
                        //还没到时间，丢弃这个数据包
                        return true;
                    }
                }
                #endregion

                #region 需要推送到应用层
                if (vFindRecord == null)
                {
                    vFindRecord = new ModelPortPacketRecord()
                    {
                        DeviceId = curPacekt.DeviceId,
                        LastSendDateTime = curPacekt.CreateTime
                    };
                    _ListPacketRecord.Add(vFindRecord);
                }
                else
                {
                    vFindRecord.LastSendDateTime = curPacekt.CreateTime;
                }
                #endregion
            }

            if (_FuncDataRecv != null)
            {
                return _FuncDataRecv(curPacekt);
            }

            return false;
        }
        #endregion

        #region 断开连接
        private void DisConnectPort(string portName)
        {
            lock (_LockListConnectDevice)
            {
                var vFind = _ListConnectDevice.Find(s => s._PortName == portName);
                if (vFind == null)
                {
                    return;
                }
                vFind.Disconnect(_IsPause);

                //然后从当前对象移除
                if (_IsPause)
                {
                    //如果是暂停状态，设备拔出，不直接移除

                }
                else
                {
                    _ListConnectDevice.Remove(vFind);
                }


                //然后不往应用层丢这个的数据
                //需要清空下，防止同一个端口插拔的时候
                //还缓存了上一个的数据，导致第一个数据包认为时间没到不会推送
                lock (_LockListPacketRecord)
                {
                    _ListPacketRecord.RemoveAll(s => s.DeviceId == vFind._DeviceId);
                }
            }
        }
        private void DisConnectAll()
        {
            lock (_LockListConnectDevice)
            {
                foreach (var curItem in _ListConnectDevice)
                {
                    curItem.Disconnect(_IsPause);
                }
                //然后从当前对象移除
                _ListConnectDevice.Clear();
            }
        }
        #endregion

        #region 发送数据私有方法
        private static byte[] SplitData(string strSendData)
        {
            if (string.IsNullOrWhiteSpace(strSendData))
                return null;

            try
            {
                // 统一处理格式：去掉0x、转小写、去空格
                strSendData = strSendData.ToLower().Replace("0x", " ");
                string[] parts = strSendData.Split(new[] { ' ', '\t', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);

                List<byte> result = new List<byte>();

                foreach (var part in parts)
                {
                    //两个两个字节拆分
                    if (part == "")
                    {
                        continue;
                    }
                    if (part.Length % 2 != 0)
                    {
                        return null;
                    }
                    for (int nTempIndex = 0; nTempIndex < part.Length; nTempIndex += 2)
                    {
                        string strPart = part.Substring(nTempIndex, 2);
                        if (!IsHexByte(strPart))
                            return null;

                        result.Add(Convert.ToByte(strPart, 16));
                    }
                }

                return result.ToArray();
            }
            catch
            {
                return null;
            }
        }

        // 判断是否是合法的两位十六进制
        private static bool IsHexByte(string str)
        {
            if (str.Length != 2)
                return false;

            foreach (char c in str)
            {
                if (!Uri.IsHexDigit(c))
                    return false;
            }

            return true;
        }
        private string SendData(string strPotName,
            int baudRate,
            byte[] szData)
        {
            var serialPort = new SerialPort(strPotName, baudRate, Parity.None, 8, StopBits.One);
            try
            {
                serialPort.Open();
            }
            catch (Exception ex)
            {
                return "串口被占用";
            }
            //打开成功，则发送数据
            serialPort.Write(szData, 0, szData.Length);
            serialPort.Close();
            return "";
        }
        #endregion
        private void MonitorPortRemoved(object? sender, string portName)
        {
            DisConnectPort(portName);
        }


        private void MonitorPortInserted(object? sender, string portName)
        {
            ConnectPort(new List<string>() { portName },false);
        }

    }

    internal class ModelPortPacketRecord
    {
        /// <summary>
        /// 对应了哪个端口
        /// </summary>
        public string DeviceId { get; set; }

        public DateTime LastSendDateTime { get; set; } = DateTime.MinValue;
    }
}
