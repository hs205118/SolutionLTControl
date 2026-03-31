param(
    [string]$RepoUrl,
    [string]$PackageName
)

$tempDir = "$env:TEMP\ohos_check_temp"

if (Test-Path $tempDir) {
    Remove-Item -Path $tempDir -Recurse -Force
}

Write-Host "Cloning $RepoUrl..." -ForegroundColor Cyan
git clone --depth 1 $RepoUrl $tempDir 2>&1 | Out-Null

if ($LASTEXITCODE -eq 0) {
    Write-Host "Success! Finding pubspec.yaml files..." -ForegroundColor Green
    $pubspecs = Get-ChildItem -Path $tempDir -Filter "pubspec.yaml" -Recurse
    
    foreach ($pubspec in $pubspecs) {
        $relativePath = $pubspec.DirectoryName.Replace($tempDir, "").TrimStart("\").Replace("\", "/")
        if ($relativePath -eq "") {
            $relativePath = "ROOT (no path needed)"
        }
        Write-Host "Found: $relativePath" -ForegroundColor Yellow
    }
    
    Remove-Item -Path $tempDir -Recurse -Force
} else {
    Write-Host "Failed to clone repository!" -ForegroundColor Red
}
