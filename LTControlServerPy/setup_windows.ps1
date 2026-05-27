# 修改时间：2026-05-27  修改原因：Windows环境Python安装和依赖配置脚本
# LTControlServerPy - Windows 环境安装脚本
# 用法：以管理员身份运行：.\setup_windows.ps1

param(
    [string]$PythonVersion = "3.11.0",
    [switch]$SkipPythonInstall,
    [switch]$SkipDepsInstall
)

Write-Host "=== LTControlServerPy Windows 安装脚本 ===" -ForegroundColor Cyan
Write-Host ""

# ---- 1. 查找 Python ----
function Find-Python {
    $candidates = @(
        "python",
        "python3",
        "C:\Python311\python.exe",
        "C:\Python310\python.exe",
        "C:\Python39\python.exe",
        "C:\Users\$env:USERNAME\AppData\Local\Programs\Python\Python311\python.exe",
        "C:\Users\$env:USERNAME\AppData\Local\Programs\Python\Python310\python.exe"
    )
    foreach ($c in $candidates) {
        try {
            $ver = & $c --version 2>&1
            if ($ver -match "Python 3\.(9|10|11|12)") {
                return $c
            }
        } catch {}
    }
    return $null
}

$pyExe = Find-Python
if ($pyExe) {
    $ver = & $pyExe --version 2>&1
    Write-Host "[OK] 找到 Python: $pyExe ($ver)" -ForegroundColor Green
} else {
    Write-Host "[WARN] 未找到 Python 3.9+" -ForegroundColor Yellow
    if (-not $SkipPythonInstall) {
        Write-Host "尝试通过 winget 安装 Python 3.11..." -ForegroundColor Yellow
        try {
            winget install Python.Python.3.11 --silent --accept-package-agreements --accept-source-agreements
            # 刷新 PATH
            $env:PATH = [System.Environment]::GetEnvironmentVariable("PATH", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("PATH", "User")
            $pyExe = Find-Python
        } catch {
            Write-Host "[ERROR] winget 安装失败: $_" -ForegroundColor Red
        }
    }
    
    if (-not $pyExe) {
        Write-Host ""
        Write-Host "请手动安装 Python 3.9+:" -ForegroundColor Red
        Write-Host "  1. 访问 https://www.python.org/downloads/" -ForegroundColor White
        Write-Host "  2. 下载 Python 3.11 Windows installer" -ForegroundColor White
        Write-Host "  3. 安装时勾选 'Add Python to PATH'" -ForegroundColor White
        Write-Host "  4. 重新运行此脚本" -ForegroundColor White
        exit 1
    }
}

# ---- 2. 创建虚拟环境 ----
$venvPath = "$PSScriptRoot\venv_win"
if (-not (Test-Path "$venvPath\Scripts\python.exe")) {
    Write-Host "创建虚拟环境 venv_win..." -ForegroundColor Cyan
    & $pyExe -m venv $venvPath
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] 创建虚拟环境失败" -ForegroundColor Red
        exit 1
    }
}
$pyVenv = "$venvPath\Scripts\python.exe"
$pipVenv = "$venvPath\Scripts\pip.exe"
Write-Host "[OK] 虚拟环境: $venvPath" -ForegroundColor Green

# ---- 3. 安装依赖 ----
if (-not $SkipDepsInstall) {
    Write-Host "安装依赖（requirements.txt + requirements-dev.txt）..." -ForegroundColor Cyan
    $pipArgs = @("install", "-r", "$PSScriptRoot\requirements.txt", "-r", "$PSScriptRoot\requirements-dev.txt", "-q")
    # 如果有代理问题，添加 trusted-host
    $pipArgsWithTrusted = $pipArgs + @(
        "--trusted-host", "pypi.org",
        "--trusted-host", "files.pythonhosted.org",
        "--trusted-host", "pypi.python.org"
    )
    & $pipVenv @pipArgsWithTrusted
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[WARN] 带 trusted-host 安装失败，尝试普通安装..." -ForegroundColor Yellow
        & $pipVenv @pipArgs
    }
    if ($LASTEXITCODE -eq 0) {
        Write-Host "[OK] 依赖安装完成" -ForegroundColor Green
    } else {
        Write-Host "[ERROR] 依赖安装失败，请检查网络" -ForegroundColor Red
        exit 1
    }
}

# ---- 4. 创建便捷脚本 ----
$runServerScript = @"
@echo off
cd /d "$PSScriptRoot"
call "$venvPath\Scripts\activate.bat"
python run.py
"@
Set-Content -Path "$PSScriptRoot\run_server.bat" -Value $runServerScript -Encoding UTF8

$runTestsScript = @"
@echo off
cd /d "$PSScriptRoot"
call "$venvPath\Scripts\activate.bat"
python -m pytest tests/ -v --tb=short %*
"@
Set-Content -Path "$PSScriptRoot\run_tests.bat" -Value $runTestsScript -Encoding UTF8

Write-Host ""
Write-Host "=== 安装完成！===" -ForegroundColor Green
Write-Host ""
Write-Host "运行服务器：" -ForegroundColor Cyan
Write-Host "  .\run_server.bat" -ForegroundColor White
Write-Host ""
Write-Host "运行测试：" -ForegroundColor Cyan
Write-Host "  .\run_tests.bat" -ForegroundColor White
Write-Host ""
Write-Host "激活虚拟环境（手动）：" -ForegroundColor Cyan
Write-Host "  .\venv_win\Scripts\Activate.ps1" -ForegroundColor White
