@echo off
REM 修改时间：2026-05-31  修改原因：新增一键进程级联调压测启动脚本
cd /d "%~dp0"

if exist "%~dp0venv_win\Scripts\python.exe" (
    echo Using Windows venv...
    "%~dp0venv_win\Scripts\python.exe" "%~dp0tools\relay_e2e_stress.py" --server http://127.0.0.1:6688 --duration-sec 60 --interval-ms 20 %*
    goto :EOF
)

python "%~dp0tools\relay_e2e_stress.py" --server http://127.0.0.1:6688 --duration-sec 60 --interval-ms 20 %*
