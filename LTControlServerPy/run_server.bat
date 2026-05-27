@echo off
REM 修改时间：2026-05-27  修改原因：Windows环境快速启动脚本
cd /d "%~dp0"

REM 优先使用 Windows venv
if exist "%~dp0venv_win\Scripts\python.exe" (
    echo Using Windows venv...
    call "%~dp0venv_win\Scripts\activate.bat"
    python run.py
    goto :EOF
)

REM 回退：查找系统 Python
where python >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    python run.py
    goto :EOF
)

echo [ERROR] Python not found. Please run setup_windows.ps1 first.
pause
