# 克隆仓库到临时目录查看结构
$tempDir = "$env:TEMP\flutter_blue_plus_ohos_check"
$repoUrl = "https://gitcode.com/openharmony-sig/fluttertpc_flutter_blue_plus.git"

Write-Host "正在克隆仓库到临时目录..." -ForegroundColor Cyan
Write-Host "临时目录: $tempDir" -ForegroundColor Yellow

# 删除旧的临时目录
if (Test-Path $tempDir) {
    Remove-Item -Path $tempDir -Recurse -Force
}

# 克隆仓库（浅克隆以节省时间）
git clone --depth 1 $repoUrl $tempDir

if ($LASTEXITCODE -eq 0) {
    Write-Host "`n仓库结构:" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    
    # 显示顶层目录结构
    Get-ChildItem -Path $tempDir -Depth 1 | ForEach-Object {
        Write-Host $_.FullName.Replace($tempDir, ".")
    }
    
    Write-Host "`n查找所有 pubspec.yaml 文件:" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    
    # 查找所有 pubspec.yaml 文件
    Get-ChildItem -Path $tempDir -Filter "pubspec.yaml" -Recurse | ForEach-Object {
        $relativePath = $_.DirectoryName.Replace($tempDir, "").TrimStart("\")
        Write-Host "找到: $relativePath" -ForegroundColor Yellow
        Write-Host "  完整路径: $($_.FullName)" -ForegroundColor Gray
    }
    
    Write-Host "`n清理临时目录..." -ForegroundColor Cyan
    Remove-Item -Path $tempDir -Recurse -Force
    
    Write-Host "`n完成！请根据上面找到的 pubspec.yaml 路径配置 path 参数" -ForegroundColor Green
} else {
    Write-Host "克隆失败！请检查网络连接或仓库地址" -ForegroundColor Red
}
