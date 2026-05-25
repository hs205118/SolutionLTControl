//#define DEVICE_CHANGE_TEST

using LTCore.Model;
using System.IO.Ports;

namespace LTCore
{
    internal class SerialPortManager : CoreBase
    {
        /// <summary>
        /// 端口名字
        /// </summary>
        public string _PortName { get; set; } = "";

        /// <summary>
        /// 为了解决我正在扫描的时候
        /// 插入一个设备
        /// 导致我插入的设备被当作需要扫描的
        /// 但是我插入的设备又不去处理扫描结束的线程
        /// 所以每次Scan的时候
        /// 对Scan的设备做个标记
        /// </summary>
        public bool _IsScanConnect { get; set; } = false;

        /// <summary>
        /// 当前这个串口连接状态
        /// </summary>
        public EnumSerialPortStatue _ConnectStatue { get; set; } = EnumSerialPortStatue.E_FREE;

        /// <summary>
        /// 为了防止调用的快速调用ConnectSync函数，导致状态的判断失效，加Lock
        /// </summary>
        protected object _LockConnectStatue {  get; set; } = new object();

        protected Action<bool> _ActionConnectFinish { get; set; } = delegate { };

        protected Func<byte,bool> _FuncConnectSuccess { get; set; }
        /// <summary>
        /// 当前操作的串口对象
        /// </summary>
        protected SerialPort _CurConnectSerialPort { get; set; }

        /// <summary>
        /// 注册收到有效数据的通知
        /// </summary>
        protected TaskCompletionSource<bool> _TaskCompletion { get; set; }

        /// <summary>
        /// 缓存数据
        /// </summary>
        protected List<byte> _ListCacheData = new List<byte>();

        /// <summary>
        /// _ListCacheData 的锁
        /// </summary>
        protected object _LockListCacheData {  get; set; } = new object();

        /// <summary>
        /// 通知处理线程有数据收到
        /// </summary>
        protected readonly AutoResetEvent _DataEvent = new(false);

        /// <summary>
        /// 设置是否将解析
        /// </summary>
        protected bool _ExitParseDataThread { get; set; } = false;

        /// <summary>
        /// 设备插拔
        /// </summary>
        protected Func<ModelPortInsertRemovParam, bool> _FuncPortInsertRemove { get; set; }
        /// <summary>
        /// 收到数据
        /// </summary>
        protected Func<ModelNewDataParam, bool> _FuncDataRecv { get; set; }

        public string _DeviceName { get; set; } = "";

        public byte _DeviceCode { get; set; } = 0x00;

        /// <summary>
        /// 用于数据解析
        /// </summary>
        private ModelDeviceConfig _CurDeviceConfig { get; set; }

        public string _DeviceId {  get; set; } = Guid.NewGuid().ToString();

        /// <summary>
        /// 一个设备在我们界面需要对应多个设备
        /// </summary>
        protected List<ModelSendDeviceId> _ListSendDeviceId {  get; set; } = new List<ModelSendDeviceId>();

        protected byte? _LastDeviceCode { get; set; } = null;

        protected Func<bool> _FuncGetConnectStop { get; set; } = null;

#if DEVICE_CHANGE_TEST
        /// <summary>
        /// 测试设备改变
        /// </summary>
        protected int _DeviceChangeTestTempValue = -1;
#endif

        #region 构造函数
        public SerialPortManager(string strPortName
            , Func<ModelPortInsertRemovParam, bool> funcPortInsertRemove
            , Func<ModelNewDataParam, bool> funcDataRecv
            , Action<EnumMessageType, string> actionMessage
            , ModelDeviceConfig curDeviceConfig
            )
            : base(actionMessage)
        {
            _PortName = strPortName;
            _FuncPortInsertRemove = funcPortInsertRemove;
            _FuncDataRecv = funcDataRecv;
            _CurDeviceConfig = curDeviceConfig;
        }
        #endregion

        #region ConnectSync
        private void ExecuteActionConnectFinish(bool bConnectSuccess)
        {
            _IsScanConnect = false;
            if(_ActionConnectFinish != null)
            {
                _ActionConnectFinish(bConnectSuccess);
            }
        }
        public void ConnectSync(List<int> li波特率
            ,Func<byte,bool> funcConnectSuccess
            , Action<bool> actionConnectFinish
            , Func<bool> funcGetConnectStop
            ,int nMaxWaitSecond)
        {
            _ActionConnectFinish = actionConnectFinish;
            _FuncConnectSuccess = funcConnectSuccess;

            lock (_LockConnectStatue) 
            {
                #region 1. 如果当前端口还在扫描，则不进行扫描
                if (_ConnectStatue == EnumSerialPortStatue.E_CONNECTING)
                {
                    ExecuteActionConnectFinish(false);
                    ActionInfo(LogFormat.Of("端口正在连接不重复", _PortName));
                    return;
                }
                if (_ConnectStatue == EnumSerialPortStatue.E_CONNECTED)
                {
                    ExecuteActionConnectFinish(true);
                    ActionInfo(LogFormat.Of("端口已连接跳过", _PortName));
                    return;
                }
                #endregion

                #region 2. 开始进行连接操作，标记状态
                _ConnectStatue = EnumSerialPortStatue.E_CONNECTING;
                #endregion
            }

            ///此时注册一个是否停止的回调函数
            _FuncGetConnectStop = funcGetConnectStop;

            #region 3.执行连接动作
            Thread t = new Thread(() => 
            {
                DoConnect(li波特率, nMaxWaitSecond);
            });
            t.IsBackground = true;
            t.Start();
            #endregion
        }
        #endregion

        #region Disconnect
        public void Disconnect(bool bPause)
        {
            try
            {
                if (_ConnectStatue == EnumSerialPortStatue.E_CONNECTING)
                {
                    //如果是正在连接
                    //也是下面的断开逻辑
                }
                else if(_ConnectStatue == EnumSerialPortStatue.E_CONNECTED)
                {
                    if(!bPause)
                    {
                        foreach(var curDeviceId in _ListSendDeviceId)
                        {
                            //断开所有设备
                            //UnitCode为0x00，这样肯定查不到数据，所以无所谓
                            //而且是断开
                            PortInsertRemove(curDeviceId.DeviceId,0x00, false);
                        }
                        
                    }
                    else
                    {
                        //如果是暂停状态，拔出消息不推送到应用层
                        //do nothing
                    }
                    
                }
                _TaskCompletion.TrySetResult(false);
                //应用初始化失败，退出处理的线程
                _ExitParseDataThread = true;
                //通知处理线程需要继续处理了
                _DataEvent.Set();
                //更新这个的状态为free，让后面继续操作
                try
                {
                    if(_CurConnectSerialPort.IsOpen)
                    {
                        _CurConnectSerialPort.Close();
                    }
                    
                }
                catch(Exception)
                {
                }

                if(bPause)
                {
                    _PortName = "Disconnected";
                    _ConnectStatue = EnumSerialPortStatue.E_DISCONNECTED;
                }
                else
                {
                    _ConnectStatue = EnumSerialPortStatue.E_FREE;
                }
                
            }
            catch(Exception ex)
            {
                ActionError("Disconnect:" + ex.Message);
            }
        }
        #endregion

        #region DoConnect
        /// <summary>
        /// 如果是0，表示一直等待，如果是10，则
        /// </summary>
        /// <param name="li波特率"></param>
        /// <param name="nMaxWaitSecond"></param>
        private void DoConnect(List<int> li波特率, int nMaxWaitSecond)
        {
            #region 注释
            //1. 循环遍历波特率，尝试去连接

            //2. 如果连接成功，标记连接状态
            //2.1 传递消息给应用层插入成功
            //2.2 不断处理消息接收

            //3. 如果连接失败，标记状态，但是不释放当前对象

            //4. 如果拔出消息，则释放当前对象

            //5. 应用层功能1：Start扫描所有端口
            //5.1 注册插拔事件
            //5.2 循环遍历当前有的接口，执行Connect函数
            //5.3 ScanAagain怎么判断所有扫描都结束了？
            //5.3.1 我只要调用ConnectSync，不管什么情况都回调一个处理完成的接口，然后让调用的去做判断
            #endregion

            #region 1.注册一个数据解析的线程
            {
                _ExitParseDataThread = false;
                Thread t = new Thread(ProcessParseRecvData);
                t.IsBackground = true;
                t.Start();
            }
            #endregion

            #region 2. 执行连接操作
            try
            {
                #region 遍历波特率去连接
                foreach (var cur波特率 in li波特率)
                {
                    #region 尝试连接这个波特率
                    ActionInfo(LogFormat.Of("端口波特率连接中", _PortName, cur波特率));
                    try
                    {
                        #region 连接每个波特率之前清空目前的缓存数据
                        lock(_LockListCacheData)
                        {
                            _ListCacheData.Clear();
                        }
                        #endregion

                        #region Open
                        _CurConnectSerialPort = new SerialPort(_PortName, cur波特率, Parity.None, 8, StopBits.One);
                        _CurConnectSerialPort.DataReceived += SerialPort_DataReceived;
                        if(_CurConnectSerialPort.IsOpen)
                        {
                            //如果已经打开了，则处理下一个
                            ActionInfo(LogFormat.Of("端口被占用不连接", _PortName, cur波特率));
                            continue;
                        }

                        //每个波特率创建一个消息通知
                        _TaskCompletion = new TaskCompletionSource<bool>();

                        try
                        {
                            _CurConnectSerialPort.Open();
                        }
                        catch(Exception)
                        {
                            _CurConnectSerialPort.Close();
                            ActionInfo(LogFormat.Of("端口打开失败", _PortName, cur波特率));
                            continue;
                        }
                        #endregion

                    }
                    catch (Exception ex)
                    {
                        ActionInfo(LogFormat.Of("端口连接尝试异常", _PortName, cur波特率, ex.Message));
                        continue;
                    }
                    #endregion

                    #region 等待10秒去接收有效数据
                    if(_FuncGetConnectStop != null)
                    {
                        //是否结束由应用层控制
                        bool b超时 = false;
                        int nTryTimes = 0;
                        while(true)
                        {
                            nTryTimes++;
                            if(_FuncGetConnectStop())
                            {
                                Disconnect(false);
                                ExecuteActionConnectFinish(false);
                                //ActionInfo(_PortName + "(" + cur波特率 + ")" + ":|超过时间没有收到有效数据|");
                                return;
                            }

                            if ((nMaxWaitSecond > 0 && nTryTimes > nMaxWaitSecond))
                            {
                                //结束
                                b超时 = true;
                                break;
                            }
                            //一直等，要不就是成功，要不就是用户点击了结束
                            bool bSuccess = _TaskCompletion.Task.Wait(TimeSpan.FromSeconds(1));
                            if(bSuccess)
                            {
                                break;
                            }
                        }
                        if(b超时)
                        {
                            Disconnect(false);
                            continue;
                        }
                    }
                    else
                    {
                        bool bSuccess = _TaskCompletion.Task.Wait(TimeSpan.FromSeconds(nMaxWaitSecond));
                        if (!bSuccess)
                        {
                            _CurConnectSerialPort.Close();
                            ActionInfo(LogFormat.Of("端口超时无数据", _PortName, cur波特率));
                            continue;
                        }
                    }
                    #endregion

                    #region 标记状态为连接成功
                    _ConnectStatue = EnumSerialPortStatue.E_CONNECTED;
                    break;
                    #endregion
                }
                #endregion
            }
            catch (Exception ex)
            {
                ActionInfo(LogFormat.Of("端口连接异常", _PortName, ex.Message));
                Disconnect(false);
            }
            #endregion

            #region 3修改状态为连接结束（成功或者失败)
            if(EnumSerialPortStatue.E_CONNECTING== _ConnectStatue)
            {
                _ConnectStatue = EnumSerialPortStatue.E_FREE;
                ActionInfo(LogFormat.Of("端口连接失败", _PortName));
                ExecuteActionConnectFinish(false);
            }
            else
            {
                ActionInfo(LogFormat.Of("端口连接成功", _PortName));
                ExecuteActionConnectFinish(true);
            }
            
            #endregion
        }
        #endregion

        #region 数据来了
        private void SerialPort_DataReceived(object sender, SerialDataReceivedEventArgs e)
        {
            try
            {
                int bytesToRead = _CurConnectSerialPort.BytesToRead;
                byte[] buffer = new byte[bytesToRead];
                _CurConnectSerialPort.Read(buffer, 0, bytesToRead);

                //缓存收到的数据
                lock (_LockListCacheData)
                {
                    _ListCacheData.AddRange(buffer);
                }
                //通知处理线程有数据来了
                _DataEvent.Set();
            }
            catch (Exception)
            {
            }
        }
        #endregion

        #region 处理数据
        private void ProcessParseRecvData()
        {
            while (true)
            {
                _DataEvent.WaitOne();

                #region 等待有效数据来临
                if (_ExitParseDataThread)
                {
                    break;
                }
                #endregion

                #region 开始处理数据
                while (true)
                {
                    try
                    {
                        ModelNewDataParam curNew = new ModelNewDataParam();
                        bool bSuccess = false;

                        #region 解析一个数据包到curNew
                        lock (_LockListCacheData)
                        {
                            #region 开始执行这次数据的解析
                            {
                                int n此次处理数据 = DoParse(_ListCacheData, _CurDeviceConfig
                                , curNew, ref bSuccess);
                                if (n此次处理数据 > 0)
                                {
                                    _ListCacheData.RemoveRange(0, n此次处理数据);
                                }
                                if (n此次处理数据 == 0)
                                {
                                    //此次没有处理数据
                                    break;
                                }
                            }
                            #endregion
                        }
                        if(!bSuccess)
                        {
                            //没有解析到一个有效的数据包
                            break;
                        }
                        #endregion

                        #region 如果是检测到设备编号变化了，则以前的设备都移除
                        if(_LastDeviceCode != null && _LastDeviceCode != curNew.DeviceCode)
                        {
                            //拔出消息
                            foreach(var curDeviceId in _ListSendDeviceId)
                            {
                                PortInsertRemove(curDeviceId.DeviceId, curNew.UnitCode,false, true);
                            }
                            //清空所有设备
                            _ListSendDeviceId.Clear();
                        }
                        _LastDeviceCode = curNew.DeviceCode;
                        #endregion

                        curNew.DeviceId = _DeviceId
                                + curNew.DeviceCode.ToString("X2")
                                + curNew.UnitCode.ToString("X2");

                        #region 基于这个协议，看是否是一个新设备
                        if(_ListSendDeviceId.Find(s=>s.DeviceId == curNew.DeviceId) == null)
                        {
                            //不包含，则发送一个新设备消息，后再发送数据
                            //不再缓存数据了
                            PortInsertRemove(curNew.DeviceId, curNew.UnitCode, true);
                            _ListSendDeviceId.Add(new ModelSendDeviceId() 
                            {
                                DeviceId = curNew.DeviceId,
                                UnitCode = curNew.UnitCode
                            });
                        }
                        #endregion


                        #region 开始将解析到的数据丢到应用层
                        {
                            //通知连结的，表示连结成功了
                            _TaskCompletion.TrySetResult(true);

                            //直接丢给应用端去处理这个数据
                            curNew.PortName = _PortName;
                            _FuncDataRecv(curNew);
                        }
                        #endregion
                    }
                    catch (Exception ex)
                    {
                        //如果处理出现异常，则直接丢弃数据防止一直缓存
                        lock (_LockListCacheData)
                        {
                            _ListCacheData.Clear();
                        }
                    }
                }
#endregion
            }
        }

        private int DoParse(List<byte> liInputData
            , ModelDeviceConfig curDeviceConfig
            , ModelNewDataParam curResult
            , ref bool bSuccess)
        {
            int n协议长度 = curResult.GetProtocolLen();
            int nTempIndex = 0;
            bSuccess = false;

            #region 基础校验
            {
                if (liInputData.Count < n协议长度)
                {
                    //长度不够，则不做任何处理
                    //处理了0个字节
                    return 0;
                }
                if (liInputData[nTempIndex++] != 0x10)
                {
                    //第一个和第二个不满足格式，也只丢弃第一个字节
                    //处理一个字节
                    ActionLog(_PortName + "：数据包解析呼叫码不对("
                        + "0x" + liInputData[nTempIndex - 1].ToString("X2") + ")");
                    return 1;
                }
                if (liInputData[nTempIndex++] != 0x08)
                {
                    //第一个和第二个不满足格式，也只丢弃第一个字节
                    //处理一个字节
                    ActionLog(_PortName + "：数据包解析开始码不对("
                        + "0x" + liInputData[nTempIndex - 1].ToString("X2") + ")");
                    return 1;
                }
                //校验和
                {
                    byte cur校验和 = 0x00;
                    for (int nIndex = 1; nIndex < n协议长度 - 1; nIndex++)
                    {
                        cur校验和 += liInputData[nIndex];
                    }
                    if (liInputData[n协议长度 - 1] != cur校验和)
                    {
                        //校验和不对，也只丢弃一个字节
                        ActionLog(_PortName + "：数据包解析校验和不对");
                        return 1;
                    }
                }
            }
            #endregion

            #region 设备
            {
                curResult.DeviceCode = liInputData[nTempIndex++];
                curResult.UnitCode = liInputData[nTempIndex++];
                //先找到设备
                var vFind设备 = curDeviceConfig.ListDevices.Find(s => s.DeviceCode == curResult.DeviceCode);
                if (vFind设备 == null)
                {
                    //没有配置
                    //丢弃这个数据包
                    ActionLog(_PortName + "：数据包解析没有配置0x" + curResult.DeviceCode
                        .ToString("X2")
                        + "设备名称");
                    return n协议长度;
                }
                var v设备单位 = vFind设备.ListUnit.Find(s => s.UnitCode == curResult.UnitCode);
                if (v设备单位 == null)
                {
                    //没有配置
                    //丢弃这个数据包
                    ActionLog(_PortName + "：数据包解析没有配置‘" + vFind设备.DeviceName
                        + "’的" + curResult.UnitCode
                        .ToString("X2")
                        + "设备单位");
                    return n协议长度;
                }
                curResult.DeviceName = vFind设备.DeviceName;
                curResult.UnitName = v设备单位.UnitName;
                curResult.Material = v设备单位.Material;
            }
            #endregion

            #region 获取值
            {
                //5个字节
                int nValue =
                    GetByteValue(liInputData[nTempIndex++]) * 10000
                    + GetByteValue(liInputData[nTempIndex++]) * 1000
                    + GetByteValue(liInputData[nTempIndex++]) * 100
                    + GetByteValue(liInputData[nTempIndex++]) * 10
                    + GetByteValue(liInputData[nTempIndex++]) * 1;

                #region 小数点位
                int n正负 = -1;
                int n小数点位数 = liInputData[nTempIndex++];
                if (n小数点位数 > 9)
                {
                    //没有类型
                    //丢弃这整个包
                    ActionLog("数据包解析小数点位不对：" + n小数点位数);
                    return n协议长度;
                }
                n小数点位数 = n小数点位数 % 5;
                n正负 = (n小数点位数 > 4) ? -1 : 1;
                #endregion

                double dTemp = Math.Pow(10, n小数点位数);
                curResult.Value = (n正负) * (nValue / dTemp);
                curResult.ShowValue = curResult.Value.ToString("F" + n小数点位数);
            }
            #endregion

            curResult.CreateTime = DateTime.Now;

            bSuccess = true;
            return n协议长度;
        }

        private int GetByteValue(byte curByte)
        {
            if (curByte == 0x0A)
            {
                return 0;
            }
            return curByte;
        }
#endregion

        #region 发送数据
        #region 连接串口并发送数据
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
            return "";
        }
        #endregion

        #region 如果正在连接，则断开当前连接，然后发送一个数据后，再去重新循环连接
        #endregion

        #region 如果已连接，则直接发送数据，忽略此次设置的端口
        #endregion

        public string SendData(byte[] data)
        {
            if(_ConnectStatue != EnumSerialPortStatue.E_CONNECTED)
            {
                return "设备未连接";
            }
            if (_CurConnectSerialPort == null || !_CurConnectSerialPort.IsOpen)
            {
                return "设备未连接";
            }
            try
            {
                _CurConnectSerialPort.Write(data, 0, data.Length);
            }
            catch(Exception)
            {
                return "发送失败";
            }
            
            //发送成功
            return "";
        }
        #endregion

        #region PortInsertRemove
        private bool PortInsertRemove(string strDeviceId, byte byteUnitCode, bool bInsert,bool bCodeChange = false)
        {
            ActionLog(_PortName + ":执行" + (bInsert?"插入":"拔出") +"操作");
            ModelPortInsertRemovParam curNewDevice = new ModelPortInsertRemovParam()
            {
                DeviceId = strDeviceId,
                IsInsert = bInsert,
                IsCodeChange    = bCodeChange,
                PortName = _PortName,
                DeviceName = _DeviceName
            };
            return _FuncPortInsertRemove(curNewDevice);
        }
        #endregion
    }

    internal class ModelSendDeviceId
    {
        public string DeviceId { get; set; } = "";
        public byte UnitCode { get; set; } = 0x00;

        public ModelSendDeviceId Clone()
        {
            return new ModelSendDeviceId
            {
                DeviceId = this.DeviceId,
                UnitCode = this.UnitCode
            };
        }
    }

    /// <summary>
    /// 当前状态
    /// </summary>
    internal enum EnumSerialPortStatue
    {
        /// <summary>
        /// 空闲
        /// </summary>
        E_FREE,
        /// <summary>
        /// 正在连接
        /// </summary>
        E_CONNECTING,
        /// <summary>
        /// 我们的程序已经连接
        /// </summary>
        E_CONNECTED,
        /// <summary>
        /// 已经断开，但是因为暂停，导致还在缓存队列里面
        /// </summary>
        E_DISCONNECTED,
    }
    internal enum ModelStartResult
    {
        /// <summary>
        /// 启动失败，端口被占用
        /// </summary>
        E_START_FAILED,
        /// <summary>
        /// 无效波特率，连接成功，但是等待一定时长后没有收到数据
        /// </summary>
        E_INVALID_BAUD_RATE,
        /// <summary>
        /// 应用没有返回初始化正确的情况
        /// </summary>
        E_UI_INIT_FAILED,
        /// <summary>
        /// 收到了正确的数据
        /// </summary>
        E_SUCCESS
    }
}
