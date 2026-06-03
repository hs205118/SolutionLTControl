@echo off
REM 修改时间：2026-06-03  修改原因：启动前确保便携/本机 MySQL 在 3306 可用
cd /d "%~dp0"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\run_mysql_portable.ps1" 2>nul
if errorlevel 1 (
    echo [WARN] Portable MySQL not started. Ensure MySQL84 service is running or run scripts\setup_mysql_portable.ps1
)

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
