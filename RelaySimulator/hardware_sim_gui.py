# 修改时间：2026-05-27  修改原因：创建硬件设备模拟器GUI，参考ComTest项目实现，供三端联调测试
"""
MeterHelper 硬件设备模拟器 (GUI版)
=====================================
参考 ComTest 项目设计，模拟物理测量仪器的行为：
 - 从 ComTest/coredevlist.json 加载设备配置（设备类型、单位码等）
 - 在指定范围内随机生成测量值
 - 构造合法的 11 字节协议帧
 - 通过 TCP（默认端口 9100）将帧推送给中转模拟器

运行方式:
    python hardware_sim_gui.py

中转模拟器连接到 127.0.0.1:9100 后即可接收到帧数据。
"""

import json
import math
import os
import random
import socket
import threading
import time
import tkinter as tk
from tkinter import font as tkfont
from tkinter import messagebox, scrolledtext, ttk
from typing import List, Optional, Tuple

# ── 协议常量 ──────────────────────────────────────────────────────────────────
FRAME_LEN  = 11
HEADER_0   = 0x10
HEADER_1   = 0x08
TCP_PORT   = 9100


# ── 帧构建与解析 ──────────────────────────────────────────────────────────────

def build_frame(device_code: int, unit_code: int,
                value: float) -> bytes:
    """根据浮点测量值构造 11 字节协议帧。"""
    # 确定小数位数（最多 4 位）
    if value == 0.0:
        integer_value  = 0
        decimal_places = 0
        is_negative    = False
    else:
        is_negative = value < 0
        abs_val     = abs(value)
        # 找到合适的小数位数（0-4）
        decimal_places = 0
        for dp in range(5):
            scaled = abs_val * (10 ** dp)
            if scaled >= 1 or dp == 4:
                decimal_places = dp
                break
        integer_value = min(99999, int(round(abs_val * (10 ** decimal_places))))

    digits = []
    v = integer_value
    for _ in range(5):
        digits.append(v % 10)
        v //= 10
    digits.reverse()

    flag     = decimal_places % 5
    if is_negative:
        flag += 5

    frame    = bytearray([HEADER_0, HEADER_1,
                          device_code & 0xFF, unit_code & 0xFF,
                          *digits, flag])
    checksum = sum(frame[1:10]) & 0xFF
    frame.append(checksum)
    return bytes(frame)


def frame_to_display(frame: bytes, device_name: str = '', unit_name: str = '') -> str:
    """将帧字节转换为可读字符串。"""
    if len(frame) != FRAME_LEN:
        return f'[invalid len={len(frame)}]'
    flag           = frame[9]
    decimal_places = flag % 5
    is_negative    = flag >= 5
    digits         = [frame[i] for i in range(4, 9)]
    integer_value  = sum(d * 10 ** (4 - i) for i, d in enumerate(digits))
    value          = integer_value / (10 ** decimal_places) * (-1 if is_negative else 1)
    show           = f'{value:.{decimal_places}f}'
    dev_code       = frame[2]
    unit_code      = frame[3]
    hex_str        = frame.hex(' ').upper()
    label_dev  = f' ({device_name})' if device_name else ''
    label_unit = f' ({unit_name})'   if unit_name   else ''
    return (f'HEX: {hex_str}  →  设备码=0x{dev_code:02X}{label_dev}'
            f'  单位码=0x{unit_code:02X}{label_unit}  值={show}')


# ── 加载设备配置 ───────────────────────────────────────────────────────────────

def load_device_config() -> list:
    """从 ComTest/ComTest/coredevlist.json 加载设备列表。"""
    here        = os.path.dirname(os.path.abspath(__file__))
    candidates  = [
        os.path.join(here, '..', 'ComTest', 'ComTest', 'coredevlist.json'),
        os.path.join(here, 'coredevlist.json'),
    ]
    for path in candidates:
        if os.path.isfile(path):
            with open(path, encoding='utf-8-sig') as f:
                data = json.load(f)
            cfg = data.get('DeviceConfg', data)
            return cfg.get('ListDevices', [])
    # 内置默认设备（以防文件不存在）
    return [
        {
            'DeviceCode': 6, 'DeviceName': '超声测厚仪',
            'ListUnit': [
                {'UnitCode': 17, 'UnitName': 'mm', 'Material': '钢厚度测量'},
                {'UnitCode': 18, 'UnitName': 'mm', 'Material': '铝厚度测量'},
                {'UnitCode': 49, 'UnitName': 'inch', 'Material': '铸钢(英寸)'},
            ]
        },
        {
            'DeviceCode': 1, 'DeviceName': '涂层测厚仪',
            'ListUnit': [
                {'UnitCode': 1, 'UnitName': 'μm', 'Material': '磁性基材'},
                {'UnitCode': 2, 'UnitName': 'mm', 'Material': '非磁性基材'},
            ]
        },
    ]


# ── GUI 主体 ─────────────────────────────────────────────────────────────────

class HardwareSimApp(tk.Tk):
    # 颜色主题（与中转模拟器保持一致）
    BG         = '#1e1e2e'
    CARD       = '#2a2a3e'
    ACCENT     = '#0ea5e9'   # 天蓝色，区别于中转模拟器的紫色
    ACCENT_DRK = '#0369a1'
    SUCCESS    = '#22c55e'
    ERROR      = '#ef4444'
    WARN       = '#f59e0b'
    TEXT       = '#e2e8f0'
    TEXT_MUTED = '#94a3b8'
    BORDER     = '#374151'
    ENTRY_BG   = '#111827'

    def __init__(self):
        super().__init__()
        self.title('MeterHelper 硬件设备模拟器')
        self.geometry('760x720')
        self.minsize(660, 600)
        self.configure(bg=self.BG)

        self._devices: list = load_device_config()
        self._running         = False
        self._thread: Optional[threading.Thread] = None
        self._tcp_server: Optional[socket.socket] = None
        self._clients: List[socket.socket]        = []
        self._clients_lock    = threading.Lock()
        self._sent            = 0
        self._errors          = 0

        self._setup_styles()
        self._build_ui()
        self._on_device_change()

    # ── ttk 样式 ────────────────────────────────────────────────────────────
    def _setup_styles(self):
        s = ttk.Style(self)
        s.theme_use('clam')
        s.configure('TFrame',      background=self.BG)
        s.configure('Card.TFrame', background=self.CARD)
        s.configure('TLabel',      background=self.BG,   foreground=self.TEXT,  font=('Segoe UI', 10))
        s.configure('Card.TLabel', background=self.CARD, foreground=self.TEXT,  font=('Segoe UI', 10))
        s.configure('Muted.TLabel',background=self.CARD, foreground=self.TEXT_MUTED, font=('Segoe UI', 9))
        s.configure('Accent.TButton', background=self.ACCENT,  foreground='white',
                    font=('Segoe UI', 10, 'bold'), borderwidth=0)
        s.map('Accent.TButton', background=[('active', self.ACCENT_DRK)])
        s.configure('Green.TButton', background=self.SUCCESS, foreground='white',
                    font=('Segoe UI', 10, 'bold'), borderwidth=0)
        s.map('Green.TButton', background=[('active', '#16a34a')])
        s.configure('Red.TButton', background=self.ERROR, foreground='white',
                    font=('Segoe UI', 10, 'bold'), borderwidth=0)
        s.map('Red.TButton', background=[('active', '#dc2626')])
        s.configure('TEntry',    fieldbackground=self.ENTRY_BG, foreground=self.TEXT,
                    insertcolor=self.TEXT, bordercolor=self.BORDER)
        s.configure('TSpinbox',  fieldbackground=self.ENTRY_BG, foreground=self.TEXT,
                    insertcolor=self.TEXT)
        s.configure('TCombobox', fieldbackground=self.ENTRY_BG, foreground=self.TEXT,
                    selectbackground=self.ACCENT)
        s.configure('TLabelframe',       background=self.CARD, foreground=self.TEXT)
        s.configure('TLabelframe.Label', background=self.CARD, foreground=self.ACCENT,
                    font=('Segoe UI', 10, 'bold'))

    # ── UI 构建 ─────────────────────────────────────────────────────────────
    def _build_ui(self):
        # 标题栏
        title_f = tk.Frame(self, bg=self.ACCENT, height=48)
        title_f.pack(fill='x')
        title_f.pack_propagate(False)
        tk.Label(title_f, text='⚙  MeterHelper  硬件设备模拟器',
                 bg=self.ACCENT, fg='white',
                 font=('Segoe UI', 14, 'bold')).pack(side='left', padx=16, pady=8)
        tk.Label(title_f, text='TCP :9100',
                 bg=self.ACCENT, fg='#bae6fd',
                 font=('Segoe UI', 9)).pack(side='right', padx=16)

        # 滚动区
        canvas    = tk.Canvas(self, bg=self.BG, highlightthickness=0)
        scrollbar = ttk.Scrollbar(self, orient='vertical', command=canvas.yview)
        self._sf  = ttk.Frame(canvas)
        self._sf.bind('<Configure>',
                      lambda e: canvas.configure(scrollregion=canvas.bbox('all')))
        canvas.create_window((0, 0), window=self._sf, anchor='nw')
        canvas.configure(yscrollcommand=scrollbar.set)
        canvas.pack(side='left', fill='both', expand=True)
        scrollbar.pack(side='right', fill='y')
        self.bind('<MouseWheel>', lambda e: canvas.yview_scroll(-1 * (e.delta // 120), 'units'))

        pad = {'padx': 12, 'pady': 6}
        self._build_tcp_section(**pad)
        self._build_device_section(**pad)
        self._build_value_section(**pad)
        self._build_controls_section(**pad)
        self._build_log_section(**pad)
        self._build_statusbar()

    def _card(self, title: str) -> ttk.LabelFrame:
        return ttk.LabelFrame(self._sf, text=f'  {title}  ')

    # ── TCP 服务器信息 ───────────────────────────────────────────────────────
    def _build_tcp_section(self, **pad):
        f = self._card('🌐  TCP 服务端（中转模拟器连此端口）')
        f.pack(fill='x', **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='x', padx=8, pady=6)

        row = ttk.Frame(inner, style='Card.TFrame')
        row.pack(fill='x')
        ttk.Label(row, text='监听地址:', style='Card.TLabel', width=12).pack(side='left')
        self._bind_addr = tk.StringVar(value='0.0.0.0')
        ttk.Entry(row, textvariable=self._bind_addr, width=18).pack(side='left', padx=(0, 12))
        ttk.Label(row, text='端口:', style='Card.TLabel').pack(side='left')
        self._bind_port = tk.IntVar(value=TCP_PORT)
        ttk.Spinbox(row, from_=1024, to=65535, textvariable=self._bind_port, width=7).pack(side='left', padx=(0, 12))
        ttk.Button(row, text='启动监听', style='Accent.TButton',
                   command=self._start_tcp_server).pack(side='left', padx=(0, 8))
        self._tcp_status = tk.Label(inner, text='● 未启动', bg=self.CARD,
                                    fg=self.TEXT_MUTED, font=('Segoe UI', 9))
        self._tcp_status.pack(anchor='w', pady=(4, 0))

    # ── 设备配置 ────────────────────────────────────────────────────────────
    def _build_device_section(self, **pad):
        f = self._card('🔧  设备类型配置')
        f.pack(fill='x', **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='x', padx=8, pady=6)

        # 设备选择
        r1 = ttk.Frame(inner, style='Card.TFrame')
        r1.pack(fill='x', pady=2)
        ttk.Label(r1, text='设备类型:', style='Card.TLabel', width=10).pack(side='left')
        dev_names = [f"[0x{d.get('DeviceCode',0):02X}] {d.get('DeviceName','')}" for d in self._devices]
        self._dev_var = tk.StringVar()
        self._dev_cb  = ttk.Combobox(r1, textvariable=self._dev_var, values=dev_names,
                                      state='readonly', width=35)
        self._dev_cb.pack(side='left', padx=(0, 8))
        if dev_names:
            self._dev_cb.current(0)
        self._dev_cb.bind('<<ComboboxSelected>>', lambda _: self._on_device_change())

        # 单位选择
        r2 = ttk.Frame(inner, style='Card.TFrame')
        r2.pack(fill='x', pady=2)
        ttk.Label(r2, text='量程单位:', style='Card.TLabel', width=10).pack(side='left')
        self._unit_var = tk.StringVar()
        self._unit_cb  = ttk.Combobox(r2, textvariable=self._unit_var, state='readonly', width=35)
        self._unit_cb.pack(side='left')
        self._unit_cb.bind('<<ComboboxSelected>>', lambda _: self._update_frame_preview())

    def _on_device_change(self):
        idx = self._dev_cb.current()
        if idx < 0 or idx >= len(self._devices):
            return
        dev   = self._devices[idx]
        units = dev.get('ListUnit', [])
        unit_labels = [
            f"[0x{u.get('UnitCode',0):02X}] {u.get('UnitName','')} {u.get('Material','')}"
            for u in units
        ]
        self._unit_cb['values'] = unit_labels
        if unit_labels:
            self._unit_cb.current(0)
        self._update_frame_preview()

    def _get_selected(self) -> Tuple[int, int, str, str]:
        """Return (device_code, unit_code, device_name, unit_name)."""
        didx = self._dev_cb.current()
        if didx < 0 or didx >= len(self._devices):
            return 1, 1, '', ''
        dev     = self._devices[didx]
        dev_code= int(dev.get('DeviceCode', 1))
        dev_name= dev.get('DeviceName', '')
        units   = dev.get('ListUnit', [])
        uidx    = self._unit_cb.current()
        if 0 <= uidx < len(units):
            unit      = units[uidx]
            unit_code = int(unit.get('UnitCode', 1))
            unit_name = unit.get('UnitName', '')
        else:
            unit_code, unit_name = 1, ''
        return dev_code, unit_code, dev_name, unit_name

    # ── 数值范围配置 ────────────────────────────────────────────────────────
    def _build_value_section(self, **pad):
        f = self._card('📊  数值范围与预览')
        f.pack(fill='x', **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='x', padx=8, pady=6)

        r1 = ttk.Frame(inner, style='Card.TFrame')
        r1.pack(fill='x', pady=2)
        ttk.Label(r1, text='最小值:', style='Card.TLabel', width=10).pack(side='left')
        self._min_val = tk.DoubleVar(value=1.0)
        ttk.Entry(r1, textvariable=self._min_val, width=12).pack(side='left', padx=(0, 16))
        ttk.Label(r1, text='最大值:', style='Card.TLabel').pack(side='left')
        self._max_val = tk.DoubleVar(value=99.99)
        ttk.Entry(r1, textvariable=self._max_val, width=12).pack(side='left')

        r2 = ttk.Frame(inner, style='Card.TFrame')
        r2.pack(fill='x', pady=(6, 2))
        ttk.Label(r2, text='帧预览:', style='Card.TLabel', width=10).pack(side='left')
        self._preview_var = tk.StringVar(value='--')
        tk.Label(r2, textvariable=self._preview_var, bg=self.ENTRY_BG, fg='#a5f3fc',
                 font=('Consolas', 9), anchor='w', padx=6, pady=4,
                 relief='flat').pack(side='left', fill='x', expand=True)

        ttk.Button(inner, text='刷新预览', style='Accent.TButton',
                   command=self._update_frame_preview).pack(anchor='w', pady=(4, 0))

    def _update_frame_preview(self, *_):
        try:
            minv = float(self._min_val.get())
            maxv = float(self._max_val.get())
        except (ValueError, tk.TclError):
            self._preview_var.set('参数错误')
            return
        val  = random.uniform(minv, maxv)
        dc, uc, dn, un = self._get_selected()
        frame = build_frame(dc, uc, val)
        self._preview_var.set(frame_to_display(frame, dn, un))

    # ── 发送控制 ────────────────────────────────────────────────────────────
    def _build_controls_section(self, **pad):
        f = self._card('🚀  发送控制')
        f.pack(fill='x', **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='x', padx=8, pady=6)

        row = ttk.Frame(inner, style='Card.TFrame')
        row.pack(fill='x')

        self._btn_once = ttk.Button(row, text='发送一帧', style='Accent.TButton',
                                    command=self._send_once, width=14)
        self._btn_once.pack(side='left', padx=(0, 8))

        self._btn_auto = ttk.Button(row, text='▶  开始自动', style='Green.TButton',
                                    command=self._toggle_auto, width=14)
        self._btn_auto.pack(side='left', padx=(0, 8))

        ttk.Label(row, text='间隔(s):', style='Card.TLabel').pack(side='left')
        self._interval = tk.DoubleVar(value=2.0)
        ttk.Spinbox(row, from_=0.5, to=60, increment=0.5,
                    textvariable=self._interval, width=6).pack(side='left', padx=(0, 16))

        ttk.Button(row, text='清空计数', style='Red.TButton',
                   command=self._reset_counts).pack(side='right')

    # ── 日志 ────────────────────────────────────────────────────────────────
    def _build_log_section(self, **pad):
        f = self._card('📋  帧发送日志')
        f.pack(fill='both', expand=True, **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='both', expand=True, padx=8, pady=6)

        self._log = scrolledtext.ScrolledText(
            inner, height=10, bg=self.ENTRY_BG, fg=self.TEXT,
            font=('Consolas', 9), insertbackground=self.TEXT,
            relief='flat', padx=6, pady=4, state='disabled',
        )
        self._log.pack(fill='both', expand=True)
        self._log.tag_config('ok',   foreground=self.SUCCESS)
        self._log.tag_config('err',  foreground=self.ERROR)
        self._log.tag_config('warn', foreground=self.WARN)
        self._log.tag_config('ts',   foreground=self.TEXT_MUTED)
        self._log.tag_config('hex',  foreground='#a5f3fc')
        self._log.tag_config('info', foreground='#93c5fd')

        btn_row = ttk.Frame(inner, style='Card.TFrame')
        btn_row.pack(fill='x', pady=(4, 0))
        ttk.Button(btn_row, text='清空日志', style='Red.TButton',
                   command=self._clear_log).pack(side='right')

    # ── 状态栏 ─────────────────────────────────────────────────────────────
    def _build_statusbar(self):
        bar = tk.Frame(self, bg=self.CARD, height=26)
        bar.pack(fill='x', side='bottom')
        bar.pack_propagate(False)
        self._status_mode = tk.Label(bar, text='● 空闲', bg=self.CARD,
                                     fg=self.TEXT_MUTED, font=('Segoe UI', 9))
        self._status_mode.pack(side='left', padx=12)
        self._conn_label = tk.Label(bar, text='已连接客户端: 0', bg=self.CARD,
                                    fg=self.TEXT_MUTED, font=('Segoe UI', 9))
        self._conn_label.pack(side='left', padx=12)
        self._count_label = tk.Label(bar, text='已发: 0  错误: 0', bg=self.CARD,
                                     fg=self.TEXT_MUTED, font=('Segoe UI', 9))
        self._count_label.pack(side='right', padx=12)

    # ── TCP 服务器 ──────────────────────────────────────────────────────────
    def _start_tcp_server(self):
        if self._tcp_server is not None:
            self._log_msg('TCP 服务已在运行中。', 'warn')
            return
        addr = self._bind_addr.get().strip()
        port = int(self._bind_port.get())
        try:
            srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            srv.bind((addr, port))
            srv.listen(5)
            srv.settimeout(1.0)
            self._tcp_server = srv
        except OSError as e:
            self._log_msg(f'TCP 启动失败: {e}', 'err')
            return

        self._tcp_status.config(text=f'● 监听中  {addr}:{port}', fg=self.SUCCESS)
        threading.Thread(target=self._accept_loop, daemon=True).start()
        self._log_msg(f'TCP 服务启动  {addr}:{port}，等待中转模拟器连接…', 'info')

    def _accept_loop(self):
        while self._tcp_server:
            try:
                conn, addr = self._tcp_server.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            with self._clients_lock:
                self._clients.append(conn)
            n = len(self._clients)
            self.after(0, lambda n=n: self._conn_label.config(text=f'已连接客户端: {n}'))
            self._log_msg(f'✓ 中转模拟器连接: {addr[0]}:{addr[1]}', 'ok')
            threading.Thread(target=self._client_watchdog,
                             args=(conn,), daemon=True).start()

    def _client_watchdog(self, conn: socket.socket):
        """等待客户端断开并从列表移除。"""
        try:
            conn.recv(1, socket.MSG_PEEK)
        except OSError:
            pass
        with self._clients_lock:
            if conn in self._clients:
                self._clients.remove(conn)
        n = len(self._clients)
        self.after(0, lambda n=n: self._conn_label.config(text=f'已连接客户端: {n}'))
        self._log_msg('中转模拟器断开连接。', 'warn')

    def _broadcast_frame(self, frame: bytes):
        """将帧广播到所有已连接的客户端。"""
        dead = []
        with self._clients_lock:
            for c in self._clients:
                try:
                    c.sendall(frame)
                except OSError:
                    dead.append(c)
            for c in dead:
                self._clients.remove(c)
        return len(dead) == 0

    # ── 帧生成与发送 ────────────────────────────────────────────────────────
    def _make_frame(self) -> Optional[Tuple[bytes, str, str]]:
        try:
            minv = float(self._min_val.get())
            maxv = float(self._max_val.get())
            if minv > maxv:
                minv, maxv = maxv, minv
        except (ValueError, tk.TclError):
            return None
        val  = random.uniform(minv, maxv)
        dc, uc, dn, un = self._get_selected()
        frame = build_frame(dc, uc, val)
        desc  = frame_to_display(frame, dn, un)
        return frame, desc, un

    def _do_send(self):
        result = self._make_frame()
        if result is None:
            self._log_msg('参数错误，无法生成帧。', 'err')
            return
        frame, desc, _un = result

        with self._clients_lock:
            client_count = len(self._clients)

        if client_count == 0:
            self._log_msg('⚠ 无中转模拟器连接，帧已生成但未发出。', 'warn')
            self._log_msg(f'  {desc}', 'hex')
            return

        ok = self._broadcast_frame(frame)
        if ok:
            self._sent += 1
            self._log_msg(f'TX → {desc}', 'hex')
        else:
            self._errors += 1
            self._log_msg('发送失败（客户端已断开）', 'err')
        self._update_counts()

    def _send_once(self):
        threading.Thread(target=self._do_send, daemon=True).start()

    def _toggle_auto(self):
        if self._running:
            self._running = False
            self._btn_auto.config(text='▶  开始自动', style='Green.TButton')
            self._status_mode.config(text='● 空闲', fg=self.TEXT_MUTED)
        else:
            self._running = True
            self._btn_auto.config(text='⏹  停止自动', style='Red.TButton')
            self._status_mode.config(text='● 自动发送中…', fg=self.SUCCESS)
            threading.Thread(target=self._auto_loop, daemon=True).start()

    def _auto_loop(self):
        while self._running:
            self._do_send()
            interval = max(0.2, float(self._interval.get()))
            slept = 0.0
            while slept < interval and self._running:
                time.sleep(0.1)
                slept += 0.1

    def _reset_counts(self):
        self._sent  = 0
        self._errors = 0
        self._update_counts()

    def _update_counts(self):
        self.after(0, lambda: self._count_label.config(
            text=f'已发: {self._sent}  错误: {self._errors}'))

    # ── 日志工具 ────────────────────────────────────────────────────────────
    def _log_msg(self, msg: str, tag: str = ''):
        def _append():
            self._log.config(state='normal')
            if tag:
                self._log.insert('end', msg + '\n', tag)
            else:
                self._log.insert('end', msg + '\n')
            self._log.see('end')
            self._log.config(state='disabled')
        self.after(0, _append)

    def _clear_log(self):
        self._log.config(state='normal')
        self._log.delete('1.0', 'end')
        self._log.config(state='disabled')

    def destroy(self):
        self._running = False
        if self._tcp_server:
            try:
                self._tcp_server.close()
            except OSError:
                pass
        super().destroy()


# ── 入口 ──────────────────────────────────────────────────────────────────────
if __name__ == '__main__':
    app = HardwareSimApp()
    app.mainloop()
