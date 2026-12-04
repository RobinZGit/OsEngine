#Requires -Version 5.1
<#
.SYNOPSIS
    Собирает подписанный APK-оболочку тренажёра (WebView + foreground-сервис + wake lock).

.DESCRIPTION
    Сборка идёт напрямую инструментами Android SDK, без Gradle:
      aapt2 -> javac -> d8 -> jar -> zipalign -> apksigner.

    Нужны JDK 17 и Android SDK с platform android-34 и build-tools 34.0.0.
    Пути можно передать параметрами или через переменные окружения
    JAVA_HOME / ANDROID_SDK_ROOT (ANDROID_HOME).

.EXAMPLE
    .\build-apk.ps1 -JavaHome 'C:\jdk-17' -SdkRoot 'C:\Android\sdk'
#>
param(
    [string]$JavaHome = $env:JAVA_HOME,
    [string]$SdkRoot = $(if ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { $env:ANDROID_HOME }),
    [string]$Output = "",
    [int]$VersionCode = 0,
    [string]$VersionName = ""
)

$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$appDir = Join-Path $scriptDir 'app'

if (-not $Output) {
    $Output = Join-Path $scriptDir '..\..\web\src\assets\apk\multilogic-trainer.apk'
}
$Output = [IO.Path]::GetFullPath($Output)

$projectRoot = [IO.Path]::GetFullPath((Join-Path $scriptDir '..\..'))
$buildFile = Join-Path $projectRoot 'installer\BUILD_NUMBER'
if ($VersionCode -le 0) {
    $VersionCode = if (Test-Path $buildFile) { [int]((Get-Content $buildFile -Raw).Trim()) } else { 653 }
}
if (-not $VersionName) {
    $VersionName = "1.0.$VersionCode"
}

if (-not $JavaHome) { throw 'Не задан JAVA_HOME (или параметр -JavaHome).' }
if (-not $SdkRoot) { throw 'Не задан ANDROID_SDK_ROOT/ANDROID_HOME (или параметр -SdkRoot).' }

$javac = Join-Path $JavaHome 'bin\javac.exe'
$jar = Join-Path $JavaHome 'bin\jar.exe'
$keytool = Join-Path $JavaHome 'bin\keytool.exe'
$buildTools = Join-Path $SdkRoot 'build-tools\34.0.0'
$aapt2 = Join-Path $buildTools 'aapt2.exe'
$d8 = Join-Path $buildTools 'd8.bat'
$zipalign = Join-Path $buildTools 'zipalign.exe'
$apksigner = Join-Path $buildTools 'apksigner.bat'
$androidJar = Join-Path $SdkRoot 'platforms\android-34\android.jar'

foreach ($tool in @($javac, $jar, $keytool, $aapt2, $d8, $zipalign, $apksigner, $androidJar)) {
    if (-not (Test-Path $tool)) { throw "Не найден инструмент: $tool" }
}

$env:JAVA_HOME = $JavaHome
$env:PATH = (Join-Path $JavaHome 'bin') + ';' + $env:PATH

$work = Join-Path ([IO.Path]::GetTempPath()) ('trainer-apk-' + [guid]::NewGuid().ToString('N'))
$classesDir = Join-Path $work 'classes'
$genDir = Join-Path $work 'gen'
$dexDir = Join-Path $work 'dex'
New-Item -ItemType Directory -Force -Path $classesDir, $genDir, $dexDir | Out-Null

function Invoke-Tool([string]$FilePath, [string[]]$Arguments) {
    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Команда завершилась с кодом ${LASTEXITCODE}: $FilePath $($Arguments -join ' ')"
    }
}

try {
    Write-Host '[1/8] aapt2 compile' -ForegroundColor Cyan
    $compiledRes = Join-Path $work 'res.zip'
    Invoke-Tool $aapt2 @('compile', '--dir', (Join-Path $appDir 'res'), '-o', $compiledRes)

    Write-Host '[2/8] aapt2 link (R.java + base APK)' -ForegroundColor Cyan
    $unsignedApk = Join-Path $work 'app-unsigned.apk'
    Invoke-Tool $aapt2 @(
        'link', '-o', $unsignedApk,
        '-I', $androidJar,
        '--manifest', (Join-Path $appDir 'AndroidManifest.xml'),
        '-R', $compiledRes,
        '--java', $genDir,
        '--min-sdk-version', '23',
        '--target-sdk-version', '34',
        '--version-code', "$VersionCode",
        '--version-name', "$VersionName",
        '--auto-add-overlay'
    )

    Write-Host '[3/8] javac' -ForegroundColor Cyan
    $sources = @(
        Get-ChildItem -Path (Join-Path $appDir 'java'), $genDir -Recurse -Filter '*.java' |
            ForEach-Object { $_.FullName }
    )
    if ($sources.Count -eq 0) { throw 'Не найдены исходники Java.' }
    $javacArgs = @('--release', '8', '-encoding', 'UTF-8', '-cp', $androidJar, '-d', $classesDir) + $sources
    Invoke-Tool $javac $javacArgs

    Write-Host '[4/8] jar' -ForegroundColor Cyan
    $classesJar = Join-Path $work 'classes.jar'
    Invoke-Tool $jar @('cf', $classesJar, '-C', $classesDir, '.')

    Write-Host '[5/8] d8 (classes.dex)' -ForegroundColor Cyan
    Invoke-Tool $d8 @('--lib', $androidJar, '--min-api', '23', '--output', $dexDir, $classesJar)

    Write-Host '[6/8] add classes.dex to APK' -ForegroundColor Cyan
    Push-Location $dexDir
    try {
        Invoke-Tool $jar @('uf', $unsignedApk, 'classes.dex')
    } finally {
        Pop-Location
    }

    Write-Host '[7/8] zipalign' -ForegroundColor Cyan
    $alignedApk = Join-Path $work 'app-aligned.apk'
    Invoke-Tool $zipalign @('-p', '-f', '4', $unsignedApk, $alignedApk)

    Write-Host '[8/8] apksigner' -ForegroundColor Cyan
    $keystore = Join-Path $scriptDir 'trainer-debug.jks'
    if (-not (Test-Path $keystore)) {
        Write-Host '  создаю debug-keystore trainer-debug.jks' -ForegroundColor Yellow
        Invoke-Tool $keytool @(
            '-genkeypair', '-noprompt',
            '-keystore', $keystore,
            '-storepass', 'android',
            '-keypass', 'android',
            '-alias', 'trainer',
            '-keyalg', 'RSA',
            '-keysize', '2048',
            '-validity', '10000',
            '-dname', 'CN=MultiLogic Trade Trainer, OU=MultiLogicTrade, O=MultiLogicTrade, L=Moscow, ST=Moscow, C=RU'
        )
    }

    $outputDir = Split-Path -Parent $Output
    if (-not (Test-Path $outputDir)) { New-Item -ItemType Directory -Force -Path $outputDir | Out-Null }
    Invoke-Tool $apksigner @(
        'sign',
        '--ks', $keystore,
        '--ks-key-alias', 'trainer',
        '--ks-pass', 'pass:android',
        '--key-pass', 'pass:android',
        '--out', $Output,
        $alignedApk
    )
    Invoke-Tool $apksigner @('verify', '--verbose', '--print-certs', $Output)

    $size = [math]::Round((Get-Item $Output).Length / 1KB, 1)
    Write-Host "Готово: $Output ($size KB), versionCode=$VersionCode, versionName=$VersionName" -ForegroundColor Green
} finally {
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
