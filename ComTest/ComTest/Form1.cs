using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Data;
using System.Drawing;
using System.IO;
using System.IO.Ports;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Xml.Linq;

namespace ComTest
{
    public partial class Form1 : Form
    {
        internal ModelDeviceConfg _DeviceConfig { get; set; }

        internal ISerialPortMonitor _SerialPortMonitor { get; set; }

        List<Model运行列表> _List运行列表 = new List<Model运行列表>() { };

        protected bool _Exit { get; set; } = false;

        private object _LockList运行列表 = new object();
        public Form1()
        {
            InitializeComponent();
            _SerialPortMonitor = new WmiSerialPortMonitor();
            _SerialPortMonitor.PortInserted += _SerialPortMonitor_PortInserted;
            _SerialPortMonitor.PortRemoved += _SerialPortMonitor_PortRemoved;
        }

        private void _SerialPortMonitor_PortRemoved(object sender, string e)
        {
            comb串口号.Items.Remove(e);

            lock (_LockList运行列表)
            {
                int nFindIndex = _List运行列表.FindIndex(s => s.串口 == e);
                if (nFindIndex >= 0)
                {
                    lvData.Items.RemoveAt(nFindIndex);
                    _List运行列表.RemoveAt(nFindIndex);
                }
            }

        }

        private void _SerialPortMonitor_PortInserted(object sender, string e)
        {
            if (_List运行列表.Find(s => s.串口 == e) != null)
            {
                return;
            }
            foreach (var curItem in comb串口号.Items)
            {
                if (curItem == e)
                {
                    return;
                }
            }

            comb串口号.Items.Insert(comb串口号.Items.Count, e);
            if (comb串口号.SelectedIndex < 0)
            {
                comb串口号.SelectedIndex = 0;
            }
        }

        private void Form1_Load(object sender, EventArgs e)
        {
            try
            {
                lvData.Columns.Add("串口");
                lvData.Columns.Add("设备名称");
                lvData.Columns.Add("设备码");
                lvData.Columns.Add("单位");
                lvData.Columns.Add("单位码");
                lvData.Columns.Add("波特率");
                lvData.Columns.Add("最小值");
                lvData.Columns.Add("最大值");

                var vTemp  = GetDevieConfig();

                _DeviceConfig = vTemp.DeviceConfg;
                _SerialPortMonitor.Start();
                for (int nIndex = 0; nIndex < _DeviceConfig.BaudrateArry.Count;
                    nIndex++)
                {
                    var cur波特率 = _DeviceConfig.BaudrateArry[nIndex];
                    comb波特率.Items.Insert(nIndex, cur波特率);
                }
                if (_DeviceConfig.BaudrateArry.Count > 0)
                {
                    comb波特率.SelectedIndex = 0;
                }

                foreach (var curName in _DeviceConfig.ListDevices)
                {
                    comb设备名称.Items.Add(curName.DeviceName);
                }
                if (_DeviceConfig.ListDevices.Count > 0)
                {
                    comb设备名称.SelectedIndex = 0;
                }

                Thread th = new Thread(() =>
                {
                    while (true)
                    {
                        if (_Exit)
                        {
                            break;
                        }
                        //发送数据
                        lock (_LockList运行列表)
                        {
                            foreach (var curItem in _List运行列表)
                            {
                                this.Invoke(new Action(() =>
                                {
                                    
                                }));

                                try
                                {
                                    List<byte> liData = new List<byte>()
                                {
                                    0x10,0x08,
                                    //仪器代码
                                    curItem.设备码,
                                    //单位码
                                    curItem.单位码
                                };
                                    #region 构造一份数据发送
                                    {
                                        Random rd = new Random();
                                        double dValue = curItem.最小值 + (curItem.最大值 - curItem.最小值) * rd.NextDouble();
                                        Add数据位(liData, dValue);

                                        //加校验位
                                        Add校验位(liData);
                                    }
                                    #endregion

                                    curItem.SerialPort.Write(liData.ToArray(), 0, liData.Count);
                                }
                                catch (Exception ex)
                                {

                                }

                                Thread.Sleep(2000);
                            }
                        }

                    }

                });
                th.Start();

            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
        }

        protected void Add数据位(List<byte> list, double dValue)
        {
            //0A 0A 02 04 05: 数据位，前面0A表示无效数据。2.45kgf
            //先把dValue转字符串
            string strTemp = dValue.ToString().Trim('0')
                .Trim('0').Trim('0').Trim('0').Trim('0').Trim('0')
                .TrimEnd('.');
            if (strTemp.StartsWith("."))
            {
                strTemp = "0" + strTemp;
            }
            string str整数 = strTemp;
            string str小数 = "";
            int n小数点PosIndex = strTemp.IndexOf('.');
            if (n小数点PosIndex < 0)
            {
                //没有小数点

            }
            else
            {
                //有小数点，先取整数
                str整数 = strTemp.Substring(0, n小数点PosIndex);
                str小数 = strTemp.Substring(n小数点PosIndex + 1);
            }

            int n整数的位数 = str整数.Length;
            int n小数长度 = str小数.Length;
            if (5 - n整数的位数 < n小数长度)
            {
                n小数长度 = 5 - n整数的位数;
                str小数 = str小数.Substring(0, n小数长度);
            }

            int nDataIndex = list.Count;

            //先构造小数
            if (str小数 != "")
            {
                int n小数Temp = int.Parse(str小数);

                for (int nIndex = 0; nIndex < n小数长度; nIndex++)
                {
                    int nTemp = n小数Temp % 10;
                    list.Insert(nDataIndex, (byte)nTemp);
                    n小数Temp = n小数Temp / 10;
                }
            }


            int n整数Temp = int.Parse(str整数);
            for (int nIndex = 0; nIndex < n整数的位数; nIndex++)
            {
                int nTemp = n整数Temp % 10;
                list.Insert(nDataIndex, (byte)nTemp);
                n整数Temp = n整数Temp / 10;
            }

            for (int nIndex = 0; nIndex < 5 - n小数长度 - n整数的位数; nIndex++)
            {
                list.Insert(nDataIndex, 0x0A);
            }

            //单位
            //如果是负数，则加
            if (n小数长度 != 0 && dValue < 0)
            {
                n小数长度 += 4;
            }
            list.Add((byte)n小数长度);
        }

        protected void Add校验位(List<byte> list)
        {
            byte curEnd = 0;
            for (int nIndex = 1; nIndex < list.Count; nIndex++)
            {
                curEnd += list[nIndex];
            }
            list.Add(curEnd);
        }
        internal ModelStartParam GetDevieConfig()
        {
            string strPath = "coredevlist.json";

#if DEBUG
            strPath = "../../coredevlist.json";
#endif

            if (!File.Exists(strPath))
            {
                MessageBox.Show("没有找到文件‘" + strPath + "’");
                return new ModelStartParam() { };
            }
            return JsonConvert.DeserializeObject<ModelStartParam>(System.IO.File.ReadAllText(strPath, Encoding.UTF8));
        }

        private void comb设备名称_SelectedIndexChanged(object sender, EventArgs e)
        {
            string strName = comb设备名称.SelectedItem.ToString();
            var vFind = _DeviceConfig.ListDevices.Find(s => s.DeviceName == strName);
            if (vFind == null)
            {
                return;
            }
            comb设备单位.Items.Clear();
            foreach (var curItem in vFind.ListUnit)
            {
                comb设备单位.Items.Add(curItem.GetHexUnitCode()
                    + " " + curItem.Material
                    + " " + curItem.UnitName);
            }
            if (vFind.ListUnit.Count > 0)
            {
                comb设备单位.SelectedIndex = 0;
            }
        }

        private void btn添加_Click(object sender, EventArgs e)
        {
            try
            {
                if (comb串口号.SelectedIndex < 0)
                {
                    MessageBox.Show("没有选择串口");
                    return;
                }

                if (comb设备单位.SelectedIndex < 0)
                {
                    MessageBox.Show("没有选择设备单位");
                    return;
                }

                if (tb最小值.Text == "")
                {
                    MessageBox.Show("请先输入最小值");
                    return;
                }
                if (tb最大值.Text == "")
                {
                    MessageBox.Show("请先输入最大值");
                    return;
                }
                double dMin = 0;
                double dMax = 0;
                if (!double.TryParse(tb最小值.Text, out dMin))
                {
                    MessageBox.Show("最小值需要是数字");
                    return;
                }
                if (!double.TryParse(tb最大值.Text, out dMax))
                {
                    MessageBox.Show("最大值需要是数字");
                    return;
                }
                if (dMin > dMax)
                {
                    MessageBox.Show("最小值不能大于最大值");
                    return;
                }

                string str设备Name = comb设备名称.SelectedItem.ToString();
                var vTemp设备名字 = _DeviceConfig.ListDevices.Find(s => s.DeviceName == str设备Name);
                var v设备单位 = vTemp设备名字.ListUnit[comb设备单位.SelectedIndex];

                Model运行列表 cur列表 = new Model运行列表()
                {
                    串口 = comb串口号.SelectedItem.ToString(),
                    设备名称 = str设备Name,
                    设备码 = vTemp设备名字.DeviceCode,
                    单位 = v设备单位.GetHexUnitCode(),
                    单位码 = v设备单位.UnitCode,
                    波特率 = comb波特率.SelectedItem.ToString(),
                    最小值 = dMin,
                    最大值 = dMax
                };
                cur列表.SerialPort = new System.IO.Ports.SerialPort()
                {
                    PortName = cur列表.串口,        // 端口号（需与实际一致）
                    BaudRate = int.Parse(cur列表.波特率),          // 波特率
                    DataBits = 8,             // 数据位
                    Parity = Parity.None,     // 校验位（None/Even/Odd）
                    StopBits = StopBits.One   // 停止位
                };
                cur列表.SerialPort.Open();

                lock (_LockList运行列表)
                {
                    _List运行列表.Add(cur列表);
                }


                //从串口列表移除
                string strTempName = comb串口号.SelectedItem.ToString();
                comb串口号.Items.Remove(strTempName);
                if (comb串口号.Items.Count > 0)
                {
                    comb串口号.SelectedIndex = 0;
                }

                lvData.Items.Add(new ListViewItem(new string[] {
                    strTempName,
                    str设备Name,
                    vTemp设备名字.GetHexDeviceCode(),
                    v设备单位.UnitName,
                    v设备单位.GetHexUnitCode(),
                    comb波特率.SelectedItem.ToString(),
                    tb最小值.Text,
                    tb最大值.Text
                })
                { });
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
        }

        private void Form1_FormClosing(object sender, FormClosingEventArgs e)
        {
            _Exit = true;
        }

        private void btn修改设备_Click(object sender, EventArgs e)
        {
            try
            {
                if (lvData.SelectedItems.Count <= 0) 
                {
                    MessageBox.Show("没有选中修改的行");
                    return;
                }
                int nIndex = lvData.SelectedItems[0].Index;
                //获取修改的设备名称
                string str设备Name = comb设备名称.SelectedItem.ToString();
                var vTemp设备名字 = _DeviceConfig.ListDevices.Find(s => s.DeviceName == str设备Name);
                var v设备单位 = vTemp设备名字.ListUnit[comb设备单位.SelectedIndex];
                //执行修改操作
                lock(_LockList运行列表)
                {
                   _List运行列表[nIndex].设备名称 = str设备Name;
                    _List运行列表[nIndex].设备码 = vTemp设备名字.DeviceCode;
                    _List运行列表[nIndex].单位 = v设备单位.UnitName;
                    _List运行列表[nIndex].单位码 = v设备单位.UnitCode;
                }
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message);
            }
        }
    }
}
