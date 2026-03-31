# 批量检查鸿蒙包仓库结构
$repos = @(
    @{
        Name = "permission_handler_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_permission_handler.git"
        CurrentPath = "permission_handler_ohos"
    },
    @{
        Name = "device_info_plus_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_packages.git"
        CurrentPath = "packages/device_info_plus/device_info_plus_ohos"
    },
    @{
        Name = "sqflite"
        Url = "https://gitcode.com/openharmony-sig/flutter_sqflite.git"
        CurrentPath = "./sqflite"
    },
    @{
        Name = "shared_preferences_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_packages.git"
        CurrentPath = "packages/shared_preferences/shared_preferences_ohos"
    },
    @{
        Name = "path_provider_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_packages.git"
        CurrentPath = "packages/path_provider/path_provider_ohos"
    },
    @{
        Name = "share_plus_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_packages.git"
        CurrentPath = "packages/share_plus/share_plus_ohos"
    },
    @{
        Name = "connectivity_plus_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_packages.git"
        CurrentPath = "packages/connectivity_plus/connectivity_plus_ohos"
    },
    @{
        Name = "geolocator_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_geolocator.git"
        CurrentPath = "geolocator_ohos"
    },
    @{
        Name = "image_picker_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_packages.git"
        CurrentPath = "packages/image_picker/image_picker_ohos"
    },
    @{
        Name = "flutter_blue_plus_ohos"
        Url = "https://gitee.com/openharmony-sig/flutter_blue_plus.git"
        CurrentPath = "flutter_blue_plus_ohos"
    }
)

$tempBase = "$env:TEMP\ohos_check"
$results = @()

foreach ($repo in $repos) {
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "检查: $($repo.Name)" -ForegroundColor Yellow
    Write-Host "仓库: $($repo.Url)" -ForegroundColor Gray
    Write-Host "当前路径: $($repo.CurrentPath)" -ForegroundColor Gray
    
    $tempDir = "$tempBase\$($repo.Name)"
    
    # 删除旧的临时目录
    if (Test-Path $tempDir) {
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    
    # 克隆仓库
    Write-Host "正在克隆..." -ForegroundColor Cyan
    git clone --depth 1 $repo.Url $tempDir 2>&1 | Out-Null
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✓ 克隆成功" -ForegroundColor Green
        
        # 查找所有 pubspec.yaml 文件
        $pubspecs = Get-ChildItem -Path $tempDir -Filter "pubspec.yaml" -Recurse -ErrorAction SilentlyContinue
        
        if ($pubspecs.Count -gt 0) {
            Write-Host "找到 $($pubspecs.Count) 个 pubspec.yaml:" -ForegroundColor Green
            foreach ($pubspec in $pubspecs) {
                $relativePath = $pubspec.DirectoryName.Replace($tempDir, "").TrimStart("\").Replace("\", "/")
                if ($relativePath -eq "") {
                    $relativePath = "根目录 (不需要 path 参数)"
                }
                Write-Host "  - $relativePath" -ForegroundColor Yellow
            }
            
            # 检查当前配置的路径是否存在
            $configuredPath = Join-Path $tempDir $repo.CurrentPath.Replace("/", "\").Replace("./", "")
            $configuredPubspec = Join-Path $configuredPath "pubspec.yaml"
            
            if (Test-Path $configuredPubspec) {
                Write-Host "✓ 当前配置的路径正确!" -ForegroundColor Green
                $results += @{
                    Name = $repo.Name
                    Status = "OK"
                    Url = $repo.Url
                    Path = $repo.CurrentPath
                }
            } else {
                Write-Host "✗ 当前配置的路径不正确!" -ForegroundColor Red
                # 尝试找到正确的路径
                $correctPath = $null
                foreach ($pubspec in $pubspecs) {
                    $content = Get-Content $pubspec.FullName -Raw
                    if ($content -match "name:\s*$($repo.Name)") {
                        $correctPath = $pubspec.DirectoryName.Replace($tempDir, "").TrimStart("\").Replace("\", "/")
                        if ($correctPath -eq "") {
                            $correctPath = "根目录 (省略 path)"
                        }
                        break
                    }
                }
                
                if ($correctPath) {
                    Write-Host "建议使用路径: $correctPath" -ForegroundColor Cyan
                    $results += @{
                        Name = $repo.Name
                        Status = "NEED_FIX"
                        Url = $repo.Url
                        CurrentPath = $repo.CurrentPath
                        CorrectPath = $correctPath
                    }
                } else {
                    Write-Host "未找到匹配的包名，请手动检查" -ForegroundColor Yellow
                    $results += @{
                        Name = $repo.Name
                        Status = "MANUAL_CHECK"
                        Url = $repo.Url
                    }
                }
            }
        } else {
            Write-Host "✗ 未找到 pubspec.yaml 文件" -ForegroundColor Red
            $results += @{
                Name = $repo.Name
                Status = "NO_PUBSPEC"
                Url = $repo.Url
            }
        }
        
        # 清理
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    } else {
        Write-Host "✗ 克隆失败 (可能是网络问题或仓库不存在)" -ForegroundColor Red
        $results += @{
            Name = $repo.Name
            Status = "CLONE_FAILED"
            Url = $repo.Url
        }
    }
}

# 输出总结
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "检查总结:" -ForegroundColor Yellow
Write-Host "========================================" -ForegroundColor Cyan

foreach ($result in $results) {
    Write-Host "`n包名: $($result.Name)" -ForegroundColor Yellow
    switch ($result.Status) {
        "OK" {
            Write-Host "  状态: ✓ 正确" -ForegroundColor Green
            Write-Host "  路径: $($result.Path)" -ForegroundColor Gray
        }
        "NEED_FIX" {
            Write-Host "  状态: ✗ 需要修复" -ForegroundColor Red
            Write-Host "  当前路径: $($result.CurrentPath)" -ForegroundColor Gray
            Write-Host "  正确路径: $($result.CorrectPath)" -ForegroundColor Green
        }
        "CLONE_FAILED" {
            Write-Host "  状态: ✗ 仓库无法访问" -ForegroundColor Red
        }
        "NO_PUBSPEC" {
            Write-Host "  状态: ✗ 仓库中无 pubspec.yaml" -ForegroundColor Red
        }
        "MANUAL_CHECK" {
            Write-Host "  状态: ? 需要手动检查" -ForegroundColor Yellow
        }
    }
}

# 清理临时目录
if (Test-Path $tempBase) {
    Remove-Item -Path $tempBase -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "`n完成!" -ForegroundColor Green
