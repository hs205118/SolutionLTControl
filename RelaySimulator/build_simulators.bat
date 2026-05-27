@echo off
:: 修改时间：2026-05-28  修改原因：新增 PyInstaller 一键打包脚本，将两个模拟器编译为独立 EXE
setlocal
cd /d "%~dp0"

set PYTHON=C:\Users\39500\AppData\Local\Programs\Python\Python311\python.exe

echo ============================================================
echo  MeterHelper 模拟器打包工具（PyInstaller）
echo ============================================================
echo.

:: 检查 Python
if not exist "%PYTHON%" (
    echo [错误] 找不到 Python: %PYTHON%
    pause & exit /b 1
)

:: 安装 PyInstaller（如已安装则跳过）
echo [1/4] 检查 PyInstaller...
"%PYTHON%" -m PyInstaller --version >nul 2>&1
if errorlevel 1 (
    echo      安装 PyInstaller...
    "%PYTHON%" -m pip install pyinstaller -q
)
echo      OK

:: 清理旧构建
echo [2/4] 清理旧构建目录...
if exist dist rmdir /s /q dist
if exist build rmdir /s /q build
echo      OK

:: 编译硬件设备模拟器
echo [3/4] 编译 硬件设备模拟器...
"%PYTHON%" -m PyInstaller ^
    --onefile ^
    --windowed ^
    --name "硬件设备模拟器" ^
    --add-data "coredevlist.json;." ^
    --icon NONE ^
    hardware_sim_gui.py
if errorlevel 1 (
    echo [错误] 硬件模拟器编译失败！
    pause & exit /b 1
)
echo      OK

:: 编译中转设备模拟器
echo [4/4] 编译 中转设备模拟器...
"%PYTHON%" -m PyInstaller ^
    --onefile ^
    --windowed ^
    --name "中转设备模拟器" ^
    --icon NONE ^
    relay_simulator_gui.py
if errorlevel 1 (
    echo [错误] 中转设备模拟器编译失败！
    pause & exit /b 1
)
echo      OK

echo.
echo ============================================================
echo  编译完成！EXE 文件位于：dist\
echo    dist\硬件设备模拟器.exe
echo    dist\中转设备模拟器.exe
echo.
echo  使用说明：
echo    硬件设备模拟器.exe              — 直接双击运行
echo    中转设备模拟器.exe              — 直接双击运行
echo    中转设备模拟器.exe --id DEV001  — 预设硬件ID（多实例）
echo ============================================================
echo.
pause
