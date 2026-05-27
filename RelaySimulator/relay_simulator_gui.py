# 修改时间：2026-05-26  修改原因：创建中转设备模拟器GUI，方便调试和演示整个流程
# 修改时间：2026-05-27  修改原因：添加硬件源模式（TCP连接硬件模拟器），修正默认服务端口为6688
"""
MeterHelper 中转设备模拟器 (GUI版)
=====================================
模拟 Air780EP 系列 DTU 中转设备的行为：
 - 构造合法的 11 字节协议帧
 - 用 HMAC-SHA256 签名后 POST 到服务器
 - 支持单次发送和自动定时发送
 - 实时日志显示

运行方式:
    python relay_simulator_gui.py

依赖:
    pip install requests
"""

import argparse
import hashlib
import hmac
import json
import math
import os
import random
import socket
import sys
import threading
import time
import tkinter as tk
from datetime import datetime, timezone
from tkinter import font as tkfont
from tkinter import messagebox, scrolledtext, ttk
from typing import Optional
import urllib.request
import urllib.error

# ── 尝试导入 requests, 若不可用则退回到 urllib ──────────────────────────────
try:
    import requests as _requests

    def _http_post(url: str, body: dict, timeout: int = 10) -> tuple:
        """Return (status_code, response_text)."""
        try:
            resp = _requests.post(url, json=body, timeout=timeout)
            return resp.status_code, resp.text.strip()
        except _requests.RequestException as exc:
            return 0, str(exc)

except ImportError:
    import urllib.request
    import urllib.error

    def _http_post(url: str, body: dict, timeout: int = 10) -> tuple:
        payload = json.dumps(body).encode('utf-8')
        req = urllib.request.Request(url, data=payload,
                                     headers={'Content-Type': 'application/json'})
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.status, resp.read().decode('utf-8', errors='replace').strip()
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode('utf-8', errors='replace').strip()
        except Exception as exc:
            return 0, str(exc)


# ── 协议帧构建 ──────────────────────────────────────────────────────────────

FRAME_LEN = 11
HEADER_0 = 0x10
HEADER_1 = 0x08


def build_frame(device_code: int = 1, unit_code: int = 1,
                integer_value: int = 123, decimal_places: int = 2,
                is_negative: bool = False) -> bytes:
    """
    构造 11 字节测量协议帧。
    actual_value = (±integer_value) / 10^decimal_places
    示例: integer_value=123, decimal_places=2 → 1.23
    """
    digits = []
    v = abs(integer_value)
    for _ in range(5):
        digits.append(v % 10)
        v //= 10
    digits.reverse()

    flag = decimal_places % 5
    if is_negative:
        flag += 5

    frame = bytearray([HEADER_0, HEADER_1, device_code & 0xFF, unit_code & 0xFF, *digits, flag])
    checksum = sum(frame[1:10]) & 0xFF
    frame.append(checksum)
    return bytes(frame)


def parse_frame(frame: bytes) -> dict:
    """Parse a frame back to readable info."""
    if len(frame) != FRAME_LEN:
        return {'valid': False, 'error': f'wrong length {len(frame)}'}
    if frame[0] != HEADER_0 or frame[1] != HEADER_1:
        return {'valid': False, 'error': 'bad header'}
    checksum = sum(frame[1:10]) & 0xFF
    if checksum != frame[10]:
        return {'valid': False, 'error': f'checksum {checksum:#x} != {frame[10]:#x}'}
    device_code = frame[2]
    unit_code = frame[3]
    digits = [frame[i] for i in range(4, 9)]
    integer_value = sum(d * 10 ** (4 - i) for i, d in enumerate(digits))
    flag = frame[9]
    decimal_places = flag % 5
    is_negative = flag >= 5
    value = integer_value / (10 ** decimal_places) * (-1 if is_negative else 1)
    show = f'{value:.{decimal_places}f}'
    return {
        'valid': True,
        'device_code': device_code,
        'unit_code': unit_code,
        'value': value,
        'show_value': show,
        'decimal_places': decimal_places,
        'is_negative': is_negative,
        'hex': frame.hex(' ').upper(),
    }


def compute_signature(secret: str, timestamp: str, payload_bytes: bytes) -> str:
    mac = hmac.new(secret.encode('utf-8'), digestmod=hashlib.sha256)
    mac.update(timestamp.encode('utf-8'))
    mac.update(b'.')
    mac.update(payload_bytes)
    return mac.hexdigest().lower()


# ── GUI 主体 ─────────────────────────────────────────────────────────────────

class App(tk.Tk):
    # ─── 颜色主题 ───
    BG = '#1e1e2e'
    CARD = '#2a2a3e'
    ACCENT = '#7c3aed'
    ACCENT_DARK = '#5b21b6'
    SUCCESS = '#22c55e'
    ERROR = '#ef4444'
    WARN = '#f59e0b'
    TEXT = '#e2e8f0'
    TEXT_MUTED = '#94a3b8'
    BORDER = '#374151'
    ENTRY_BG = '#111827'

    def __init__(self, hardware_id: str = None):
        super().__init__()
        self._initial_hardware_id = hardware_id or 'AIR780EP_TEST_001'
        self.title(f'中转设备模拟器 — {self._initial_hardware_id}')
        self.geometry('740x780')
        self.minsize(660, 680)
        self.configure(bg=self.BG)

        self._auto_running = False
        self._auto_thread: Optional[threading.Thread] = None
        self._sent = 0
        self._errors = 0
        self._current_frame: Optional[bytes] = None
        # 修改时间：2026-05-28  修改原因：增加随机游走基准值，使随机数值更贴近真实传感器数据
        self._rand_base: float = random.uniform(5.0, 30.0)
        # 硬件源 TCP 客户端状态
        self._hw_sock: Optional[socket.socket] = None
        self._hw_thread: Optional[threading.Thread] = None
        self._hw_running = False

        self._setup_styles()
        self._build_ui()
        self._update_frame_preview()

    # ─── ttk 样式 ───────────────────────────────────────────────────────────
    def _setup_styles(self):
        style = ttk.Style(self)
        style.theme_use('clam')
        style.configure('TFrame', background=self.BG)
        style.configure('Card.TFrame', background=self.CARD)
        style.configure('TLabel', background=self.BG, foreground=self.TEXT,
                        font=('Segoe UI', 10))
        style.configure('Card.TLabel', background=self.CARD, foreground=self.TEXT,
                        font=('Segoe UI', 10))
        style.configure('Header.TLabel', background=self.BG, foreground=self.TEXT,
                        font=('Segoe UI', 11, 'bold'))
        style.configure('CardHeader.TLabel', background=self.CARD, foreground=self.TEXT,
                        font=('Segoe UI', 11, 'bold'))
        style.configure('Accent.TButton', background=self.ACCENT, foreground='white',
                        font=('Segoe UI', 10, 'bold'), borderwidth=0, focusthickness=0)
        style.map('Accent.TButton', background=[('active', self.ACCENT_DARK)])
        style.configure('Green.TButton', background=self.SUCCESS, foreground='white',
                        font=('Segoe UI', 10, 'bold'), borderwidth=0)
        style.map('Green.TButton', background=[('active', '#16a34a')])
        style.configure('Red.TButton', background=self.ERROR, foreground='white',
                        font=('Segoe UI', 10, 'bold'), borderwidth=0)
        style.map('Red.TButton', background=[('active', '#dc2626')])
        style.configure('TEntry', fieldbackground=self.ENTRY_BG, foreground=self.TEXT,
                        insertcolor=self.TEXT, bordercolor=self.BORDER)
        style.configure('TSpinbox', fieldbackground=self.ENTRY_BG, foreground=self.TEXT,
                        insertcolor=self.TEXT)
        style.configure('TCheckbutton', background=self.CARD, foreground=self.TEXT,
                        font=('Segoe UI', 10))
        style.configure('TLabelframe', background=self.CARD, foreground=self.TEXT)
        style.configure('TLabelframe.Label', background=self.CARD, foreground=self.ACCENT,
                        font=('Segoe UI', 10, 'bold'))

    # ─── UI 构建 ────────────────────────────────────────────────────────────
    def _build_ui(self):
        # Title bar
        title_frame = tk.Frame(self, bg=self.ACCENT, height=48)
        title_frame.pack(fill='x')
        title_frame.pack_propagate(False)
        tk.Label(title_frame, text='⟶  MeterHelper  中转设备模拟器',
                 bg=self.ACCENT, fg='white',
                 font=('Segoe UI', 14, 'bold')).pack(side='left', padx=16, pady=8)
        self._title_hwid_lbl = tk.Label(title_frame, text=f'[{self._initial_hardware_id}]',
                                        bg=self.ACCENT, fg='#bfdbfe',
                                        font=('Segoe UI', 11))
        self._title_hwid_lbl.pack(side='left', padx=4, pady=8)

        # Scrollable content
        canvas = tk.Canvas(self, bg=self.BG, highlightthickness=0)
        scrollbar = ttk.Scrollbar(self, orient='vertical', command=canvas.yview)
        self._scroll_frame = ttk.Frame(canvas)
        self._scroll_frame.bind('<Configure>',
                                lambda e: canvas.configure(scrollregion=canvas.bbox('all')))
        canvas.create_window((0, 0), window=self._scroll_frame, anchor='nw')
        canvas.configure(yscrollcommand=scrollbar.set)
        canvas.pack(side='left', fill='both', expand=True)
        scrollbar.pack(side='right', fill='y')
        self.bind('<MouseWheel>', lambda e: canvas.yview_scroll(-1 * (e.delta // 120), 'units'))

        pad = {'padx': 12, 'pady': 6}

        self._build_server_section(**pad)
        self._build_frame_section(**pad)
        self._build_hardware_section(**pad)
        self._build_controls_section(**pad)
        self._build_log_section(**pad)
        self._build_statusbar()
        # 修改时间：2026-05-28  修改原因：支持多实例，硬件ID变化时同步更新窗口标题
        self._hardware_id.trace_add('write', self._on_hardware_id_change)

    def _card(self, title: str) -> ttk.LabelFrame:
        lf = ttk.LabelFrame(self._scroll_frame, text=f'  {title}  ',
                             style='TLabelframe')
        return lf

    # ─── 服务器配置 ─────────────────────────────────────────────────────────
    def _build_server_section(self, **pad):
        f = self._card('🌐  服务器配置')
        f.pack(fill='x', **pad)

        rows = ttk.Frame(f, style='Card.TFrame')
        rows.pack(fill='x', padx=8, pady=6)

        def row(label_txt, default='', show=None, width=38):
            r = ttk.Frame(rows, style='Card.TFrame')
            r.pack(fill='x', pady=2)
            ttk.Label(r, text=label_txt, style='Card.TLabel', width=13).pack(side='left')
            var = tk.StringVar(value=default)
            kwargs = {'textvariable': var, 'width': width}
            if show:
                kwargs['show'] = show
            e = ttk.Entry(r, **kwargs)
            e.pack(side='left', fill='x', expand=True)
            return var

        self._server_url = row('服务器地址:', 'http://127.0.0.1:6688')
        self._hardware_id = row('硬件 ID:', self._initial_hardware_id)
        self._secret_key = row('共享密钥:', 'LTControlRelaySecret2026', show='*')

        btn_row = ttk.Frame(rows, style='Card.TFrame')
        btn_row.pack(fill='x', pady=(4, 0))
        ttk.Button(btn_row, text='测试连接', style='Accent.TButton',
                   command=self._test_connection).pack(side='left', padx=(0, 8))
        self._conn_status = tk.Label(btn_row, text='未检测', bg=self.CARD,
                                     fg=self.TEXT_MUTED, font=('Segoe UI', 9))
        self._conn_status.pack(side='left')

    # ─── 帧构造参数 ─────────────────────────────────────────────────────────
    def _build_frame_section(self, **pad):
        f = self._card('🔧  帧参数设置')
        f.pack(fill='x', **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='x', padx=8, pady=6)

        # Row 1: device/unit code
        r1 = ttk.Frame(inner, style='Card.TFrame')
        r1.pack(fill='x', pady=2)
        ttk.Label(r1, text='设备类型码:', style='Card.TLabel', width=12).pack(side='left')
        self._device_code = tk.IntVar(value=1)
        ttk.Spinbox(r1, from_=0, to=255, textvariable=self._device_code,
                    width=6, command=self._update_frame_preview).pack(side='left', padx=(0, 16))
        ttk.Label(r1, text='单位码:', style='Card.TLabel').pack(side='left')
        self._unit_code = tk.IntVar(value=1)
        ttk.Spinbox(r1, from_=0, to=255, textvariable=self._unit_code,
                    width=6, command=self._update_frame_preview).pack(side='left')

        # Row 2: value / decimal places / negative
        r2 = ttk.Frame(inner, style='Card.TFrame')
        r2.pack(fill='x', pady=2)
        ttk.Label(r2, text='数值 (整数):', style='Card.TLabel', width=12).pack(side='left')
        self._int_value = tk.IntVar(value=123)
        ttk.Spinbox(r2, from_=0, to=99999, textvariable=self._int_value,
                    width=8, command=self._update_frame_preview).pack(side='left', padx=(0, 8))
        ttk.Label(r2, text='小数位:', style='Card.TLabel').pack(side='left')
        self._dec_places = tk.IntVar(value=2)
        ttk.Spinbox(r2, from_=0, to=4, textvariable=self._dec_places,
                    width=4, command=self._update_frame_preview).pack(side='left', padx=(0, 12))
        self._is_negative = tk.BooleanVar(value=False)
        ttk.Checkbutton(r2, text='负值', variable=self._is_negative,
                        command=self._update_frame_preview).pack(side='left', padx=(0, 12))
        self._auto_random = tk.BooleanVar(value=False)
        ttk.Checkbutton(r2, text='随机数值', variable=self._auto_random).pack(side='left')

        # Frame preview
        r3 = ttk.Frame(inner, style='Card.TFrame')
        r3.pack(fill='x', pady=4)
        ttk.Label(r3, text='帧预览:', style='Card.TLabel', width=12).pack(side='left')
        self._frame_hex_var = tk.StringVar(value='--')
        tk.Label(r3, textvariable=self._frame_hex_var, bg=self.ENTRY_BG, fg='#a5f3fc',
                 font=('Consolas', 10), anchor='w', padx=6, pady=4,
                 relief='flat').pack(side='left', fill='x', expand=True)

        self._frame_value_var = tk.StringVar(value='')
        tk.Label(r3, textvariable=self._frame_value_var, bg=self.CARD, fg=self.SUCCESS,
                 font=('Segoe UI', 10, 'bold')).pack(side='left', padx=8)

    # ─── 硬件源（TCP接收来自硬件模拟器的帧）──────────────────────────────────
    def _build_hardware_section(self, **pad):
        f = self._card('⚙  硬件源（连接硬件设备模拟器）')
        f.pack(fill='x', **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='x', padx=8, pady=6)

        r1 = ttk.Frame(inner, style='Card.TFrame')
        r1.pack(fill='x', pady=2)
        self._hw_enable = tk.BooleanVar(value=False)
        ttk.Checkbutton(r1, text='启用硬件源模式（接收来自硬件模拟器的帧，替代自生成）',
                        variable=self._hw_enable).pack(side='left')

        r2 = ttk.Frame(inner, style='Card.TFrame')
        r2.pack(fill='x', pady=4)
        ttk.Label(r2, text='硬件模拟器地址:', style='Card.TLabel', width=16).pack(side='left')
        self._hw_host = tk.StringVar(value='127.0.0.1')
        ttk.Entry(r2, textvariable=self._hw_host, width=18).pack(side='left', padx=(0, 8))
        ttk.Label(r2, text='端口:', style='Card.TLabel').pack(side='left')
        self._hw_port = tk.IntVar(value=9100)
        ttk.Spinbox(r2, from_=1024, to=65535, textvariable=self._hw_port, width=7).pack(side='left', padx=(0, 12))
        ttk.Button(r2, text='连接', style='Accent.TButton',
                   command=self._hw_connect, width=8).pack(side='left', padx=(0, 6))
        ttk.Button(r2, text='断开', style='Red.TButton',
                   command=self._hw_disconnect, width=8).pack(side='left')

        self._hw_status = tk.Label(inner, text='● 未连接', bg=self.CARD,
                                   fg=self.TEXT_MUTED, font=('Segoe UI', 9))
        self._hw_status.pack(anchor='w', pady=(4, 0))

    def _hw_connect(self):
        if self._hw_sock is not None:
            self._log('硬件模拟器已连接。', 'warn')
            return
        host = self._hw_host.get().strip()
        port = int(self._hw_port.get())
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            s.settimeout(5)
            s.connect((host, port))
            s.settimeout(None)
        except OSError as e:
            self._log(f'硬件模拟器连接失败: {e}', 'err')
            return
        self._hw_sock    = s
        self._hw_running = True
        self._hw_thread  = threading.Thread(target=self._hw_recv_loop, daemon=True)
        self._hw_thread.start()
        self.after(0, lambda: self._hw_status.config(
            text=f'● 已连接  {host}:{port}', fg=self.SUCCESS))
        self._log(f'✓ 已连接硬件模拟器 {host}:{port}', 'ok')

    def _hw_disconnect(self):
        self._hw_running = False
        if self._hw_sock:
            try:
                self._hw_sock.close()
            except OSError:
                pass
            self._hw_sock = None
        self.after(0, lambda: self._hw_status.config(text='● 未连接', fg=self.TEXT_MUTED))
        self._log('已断开硬件模拟器连接。', 'warn')

    def _hw_recv_loop(self):
        """持续接收来自硬件模拟器的 11 字节帧并中继到服务器。"""
        buf = b''
        while self._hw_running and self._hw_sock:
            try:
                chunk = self._hw_sock.recv(64)
            except OSError:
                break
            if not chunk:
                break
            buf += chunk
            while len(buf) >= 11:
                frame = buf[:11]
                buf   = buf[11:]
                if self._hw_enable.get():
                    threading.Thread(
                        target=self._relay_raw_frame,
                        args=(bytes(frame),),
                        daemon=True
                    ).start()
        self._hw_sock    = None
        self._hw_running = False
        self.after(0, lambda: self._hw_status.config(text='● 连接已断开', fg=self.WARN))
        self._log('硬件模拟器连接已断开。', 'warn')

    def _relay_raw_frame(self, frame: bytes):
        """对硬件模拟器传来的原始帧签名并转发到服务器（硬件源模式）。"""
        server_url  = self._server_url.get().strip().rstrip('/')
        hardware_id = self._hardware_id.get().strip()
        secret      = self._secret_key.get().strip()
        if not server_url or not hardware_id:
            self._log('请先填写服务器地址和硬件ID。', 'err')
            return
        timestamp = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        sig  = compute_signature(secret, timestamp, frame)
        body = {
            'HardwareId': hardware_id,
            'PayloadHex': frame.hex(),
            'Timestamp':  timestamp,
            'Signature':  sig,
        }
        url  = f'{server_url}/api/relayIngest/upload'
        info = parse_frame(frame)
        ts   = datetime.now().strftime('%H:%M:%S')
        self._log(f'[{ts}] HW→TX  ', 'ts', newline=False)
        self._log(frame.hex(' ').upper(), 'hex', newline=False)
        self._log(f'  value={info.get("show_value","?")}  → ', 'ts', newline=False)
        status, resp_text = _http_post(url, body)
        if status == 200:
            self._sent += 1
            self._log(f'✓ {status} {resp_text[:80]}', 'ok')
        else:
            self._errors += 1
            self._log(f'✗ {status} {resp_text[:120]}', 'err')
        self._update_counts()

    # ─── 发送控制 ────────────────────────────────────────────────────────────
    def _build_controls_section(self, **pad):
        f = self._card('🚀  发送控制')
        f.pack(fill='x', **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='x', padx=8, pady=6)

        row = ttk.Frame(inner, style='Card.TFrame')
        row.pack(fill='x', pady=2)

        self._btn_send_once = ttk.Button(row, text='发送一帧', style='Accent.TButton',
                                         command=self._send_once, width=14)
        self._btn_send_once.pack(side='left', padx=(0, 8))

        self._btn_auto_start = ttk.Button(row, text='▶  开始自动', style='Green.TButton',
                                           command=self._toggle_auto, width=14)
        self._btn_auto_start.pack(side='left', padx=(0, 8))

        ttk.Label(row, text='间隔(s):', style='Card.TLabel').pack(side='left')
        self._interval = tk.DoubleVar(value=2.0)
        ttk.Spinbox(row, from_=0.5, to=60, increment=0.5,
                    textvariable=self._interval, width=6).pack(side='left', padx=(0, 16))

        ttk.Button(row, text='清空计数', style='Red.TButton',
                   command=self._reset_counts).pack(side='right')

    # ─── 活动日志 ────────────────────────────────────────────────────────────
    def _build_log_section(self, **pad):
        f = self._card('📋  活动日志')
        f.pack(fill='both', expand=True, **pad)

        inner = ttk.Frame(f, style='Card.TFrame')
        inner.pack(fill='both', expand=True, padx=8, pady=6)

        self._log_text = scrolledtext.ScrolledText(
            inner, height=12, bg=self.ENTRY_BG, fg=self.TEXT,
            font=('Consolas', 9), insertbackground=self.TEXT,
            relief='flat', padx=6, pady=4, state='disabled',
        )
        self._log_text.pack(fill='both', expand=True)

        # Tag colors
        self._log_text.tag_config('ok', foreground=self.SUCCESS)
        self._log_text.tag_config('err', foreground=self.ERROR)
        self._log_text.tag_config('warn', foreground=self.WARN)
        self._log_text.tag_config('info', foreground='#93c5fd')
        self._log_text.tag_config('ts', foreground=self.TEXT_MUTED)
        self._log_text.tag_config('hex', foreground='#a5f3fc')

        btn_row = ttk.Frame(inner, style='Card.TFrame')
        btn_row.pack(fill='x', pady=(4, 0))
        ttk.Button(btn_row, text='清空日志', style='Red.TButton',
                   command=self._clear_log).pack(side='right')

    # ─── 状态栏 ─────────────────────────────────────────────────────────────
    def _build_statusbar(self):
        bar = tk.Frame(self, bg=self.CARD, height=26)
        bar.pack(fill='x', side='bottom')
        bar.pack_propagate(False)

        self._status_mode = tk.Label(bar, text='● 空闲', bg=self.CARD,
                                     fg=self.TEXT_MUTED, font=('Segoe UI', 9))
        self._status_mode.pack(side='left', padx=12)

        self._status_counts = tk.Label(bar, text='已发: 0  错误: 0',
                                       bg=self.CARD, fg=self.TEXT_MUTED,
                                       font=('Segoe UI', 9))
        self._status_counts.pack(side='right', padx=12)

    # ─── 帧预览更新 ──────────────────────────────────────────────────────────
    def _update_frame_preview(self, *_):
        try:
            iv = max(0, min(99999, int(self._int_value.get())))
            dp = max(0, min(4, int(self._dec_places.get())))
            dc = max(0, min(255, int(self._device_code.get())))
            uc = max(0, min(255, int(self._unit_code.get())))
            neg = self._is_negative.get()
        except (ValueError, tk.TclError):
            self._frame_hex_var.set('参数错误')
            self._frame_value_var.set('')
            self._current_frame = None
            return

        frame = build_frame(dc, uc, iv, dp, neg)
        info = parse_frame(frame)
        self._current_frame = frame
        self._frame_hex_var.set(info.get('hex', '--'))
        sign = '-' if neg else ''
        self._frame_value_var.set(f'= {sign}{info["show_value"]}  (单位码={uc})')

    def _get_frame_to_send(self) -> Optional[bytes]:
        if self._auto_random.get():
            # 修改时间：2026-05-28  修改原因：使用随机游走算法生成更贴近真实传感器的随机数据
            noise = random.gauss(0.0, 0.025)          # ±2.5% 标准差，模拟正常波动
            if random.random() < 0.05:                  # 5% 概率出现较大跳动
                noise = random.gauss(0.0, 0.10)
            self._rand_base = self._rand_base * (1.0 + noise)
            # 越界时重置到合理范围
            if self._rand_base < 0.5 or self._rand_base > 99.99:
                self._rand_base = random.uniform(5.0, 30.0)
            iv = max(1, min(99999, int(round(self._rand_base * 100))))
            dp = 2
            dc = int(self._device_code.get())
            uc = int(self._unit_code.get())
            neg = False
            frame = build_frame(dc, uc, iv, dp, neg)
            # Update preview on UI thread
            self._int_value.set(iv)
            self._dec_places.set(dp)
            self._is_negative.set(neg)
            self._update_frame_preview()
            return frame
        if self._current_frame:
            return self._current_frame
        self._update_frame_preview()
        return self._current_frame

    # ─── 发送逻辑 ────────────────────────────────────────────────────────────
    def _do_send(self) -> None:
        frame = self._get_frame_to_send()
        if frame is None:
            self._log('无效帧，请检查参数。', 'err')
            return

        server_url = self._server_url.get().strip().rstrip('/')
        hardware_id = self._hardware_id.get().strip()
        secret = self._secret_key.get().strip()

        if not server_url or not hardware_id:
            self._log('请先填写服务器地址和硬件ID。', 'err')
            return

        timestamp = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        sig = compute_signature(secret, timestamp, frame)
        body = {
            'HardwareId': hardware_id,
            'PayloadHex': frame.hex(),
            'Timestamp': timestamp,
            'Signature': sig,
        }
        url = f'{server_url}/api/relayIngest/upload'

        ts_str = datetime.now().strftime('%H:%M:%S')
        info = parse_frame(frame)
        self._log(f'[{ts_str}] TX → ', 'ts', newline=False)
        self._log(frame.hex(' ').upper(), 'hex', newline=False)
        self._log(f'  value={info.get("show_value", "?")}  → ', 'ts', newline=False)

        status, resp_text = _http_post(url, body)
        if status == 200:
            self._sent += 1
            self._log(f'✓ {status} {resp_text[:80]}', 'ok')
        else:
            self._errors += 1
            self._log(f'✗ {status} {resp_text[:120]}', 'err')

        self._update_counts()

    def _send_once(self) -> None:
        threading.Thread(target=self._do_send, daemon=True).start()

    def _toggle_auto(self) -> None:
        if self._auto_running:
            self._auto_running = False
            self._btn_auto_start.config(text='▶  开始自动', style='Green.TButton')
            self._update_mode('● 空闲', self.TEXT_MUTED)
        else:
            self._auto_running = True
            self._btn_auto_start.config(text='⏹  停止自动', style='Red.TButton')
            self._update_mode('● 自动发送中...', self.SUCCESS)
            self._auto_thread = threading.Thread(target=self._auto_loop, daemon=True)
            self._auto_thread.start()

    def _auto_loop(self) -> None:
        while self._auto_running:
            self._do_send()
            interval = max(0.2, float(self._interval.get()))
            # Sleep in small increments for responsive stop
            slept = 0.0
            while slept < interval and self._auto_running:
                time.sleep(0.1)
                slept += 0.1

    # ─── 连接测试 ────────────────────────────────────────────────────────────
    def _test_connection(self) -> None:
        def _test():
            url = self._server_url.get().strip().rstrip('/')
            test_url = f'{url}/api/verifyServer/ping'
            status, resp = _http_post(test_url, {})
            if status == 200:
                self.after(0, lambda: self._conn_status.config(
                    text=f'✓ 连接成功', fg=self.SUCCESS))
                self._log(f'连接测试: {url} → {status} OK', 'ok')
            else:
                # Fallback: try root
                status2, resp2 = _http_post(f'{url}/', {})
                if status2 > 0:
                    self.after(0, lambda: self._conn_status.config(
                        text=f'~ 服务器可达 ({status2})', fg=self.WARN))
                    self._log(f'连接测试: 服务器可达但 ping 不可用 ({status2})', 'warn')
                else:
                    self.after(0, lambda: self._conn_status.config(
                        text=f'✗ 无法连接', fg=self.ERROR))
                    self._log(f'连接测试失败: {resp or resp2}', 'err')

        threading.Thread(target=_test, daemon=True).start()

    # ─── 日志辅助 ────────────────────────────────────────────────────────────
    def _log(self, msg: str, tag: str = 'info', newline: bool = True) -> None:
        def _append():
            self._log_text.config(state='normal')
            self._log_text.insert('end', msg + ('\n' if newline else ''), tag)
            self._log_text.see('end')
            self._log_text.config(state='disabled')
        self.after(0, _append)

    def _clear_log(self) -> None:
        self._log_text.config(state='normal')
        self._log_text.delete('1.0', 'end')
        self._log_text.config(state='disabled')

    def _reset_counts(self) -> None:
        self._sent = 0
        self._errors = 0
        self._update_counts()

    def _update_counts(self) -> None:
        self.after(0, lambda: self._status_counts.config(
            text=f'已发: {self._sent}  错误: {self._errors}',
            fg=self.ERROR if self._errors else self.TEXT_MUTED
        ))

    def _update_mode(self, text: str, color: str) -> None:
        self.after(0, lambda: self._status_mode.config(text=text, fg=color))

    def _on_hardware_id_change(self, *_):
        """硬件ID变更时同步更新窗口标题和标题栏标签。"""
        hwid = self._hardware_id.get().strip()
        self.title(f'中转设备模拟器 — {hwid}' if hwid else '中转设备模拟器')
        if hasattr(self, '_title_hwid_lbl'):
            self._title_hwid_lbl.config(text=f'[{hwid}]' if hwid else '')


# ── 入口点 ────────────────────────────────────────────────────────────────────
# 修改时间：2026-05-28  修改原因：支持 --id 命令行参数预设硬件ID，方便同时打开多个实例模拟不同设备

def main():
    parser = argparse.ArgumentParser(description='MeterHelper 中转设备模拟器')
    parser.add_argument('--id', dest='hardware_id', default=None,
                        metavar='HARDWARE_ID',
                        help='预设硬件ID，例如: --id AIR780EP_DEV001')
    args, _ = parser.parse_known_args()
    app = App(hardware_id=args.hardware_id)
    app.mainloop()


if __name__ == '__main__':
    main()
