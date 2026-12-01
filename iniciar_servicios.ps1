# =======================================================================
# Script de inicio para Windows PowerShell
# =======================================================================
param(
    [switch]$Rebuild
)

$ErrorActionPreference = "Stop"
$DIR = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $DIR

Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host "  Iniciando Arquitectura Completa de Microservicios (5 Componentes)" -ForegroundColor Cyan
Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Puertos:" -ForegroundColor Yellow
Write-Host "  1. Eureka Server   : http://localhost:8761" -ForegroundColor Yellow
Write-Host "  2. API Gateway     : http://localhost:8080" -ForegroundColor Yellow
Write-Host "  3. ms-clientes     : http://localhost:8081" -ForegroundColor Yellow
Write-Host "  4. ms-premios      : http://localhost:8082" -ForegroundColor Yellow
Write-Host "  5. ms-localizaciones: http://localhost:8083" -ForegroundColor Yellow
Write-Host ""

$jars = @(
    "eureka-server\target\eureka-server-1.0.0-SNAPSHOT.jar",
    "ms-clientes\target\ms-clientes-1.0.0-SNAPSHOT.jar",
    "ms-localizaciones\target\ms-localizaciones-1.0.0-SNAPSHOT.jar",
    "ms-premios\target\ms-premios-1.0.0-SNAPSHOT.jar",
    "api-gateway\target\api-gateway-1.0.0-SNAPSHOT.jar"
)

$missingJar = $jars | Where-Object { -not (Test-Path $_) }
if ($Rebuild -or $missingJar) {
    Write-Host "[0/5] Faltan JARs en target\ (o se solicito -Rebuild). Compilando con Maven..." -ForegroundColor Yellow
    & "$DIR\mvnw.cmd" clean package -DskipTests
    if ($LASTEXITCODE -ne 0) {
        throw "Error al compilar los microservicios con Maven."
    }
    Write-Host ""
}

$dbPort = if ($env:MYSQL_PORT) { $env:MYSQL_PORT } else { "3306" }
$mysqlListening = netstat -ano | Select-String ":$dbPort\s+.*LISTENING"
if (-not $mysqlListening) {
    Write-Host "[AVISO] No se detecta MySQL escuchando en el puerto $dbPort. Inicia MySQL antes de usar los servicios." -ForegroundColor Yellow
    Write-Host ""
}

$adbCmd = Get-Command adb -ErrorAction SilentlyContinue
$adbPath = if ($adbCmd) {
    $adbCmd.Source
} elseif (Test-Path "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe") {
    "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
} else {
    $null
}

if ($adbPath) {
    $deviceLines = & $adbPath devices 2>$null | Select-Object -Skip 1
    foreach ($line in $deviceLines) {
        $parts = $line.Trim() -split "\s+"
        if ($parts.Count -ge 2 -and $parts[1] -eq "device") {
            & $adbPath -s $parts[0] reverse tcp:8080 tcp:8080 2>$null
            if ($LASTEXITCODE -eq 0) {
                Write-Host "[USB] Tunel adb reverse tcp:8080 configurado en $($parts[0])." -ForegroundColor Green
            }
        }
    }
}

Write-Host "[1/5] Levantando Eureka Server (8761)..." -ForegroundColor Green
Start-Process cmd.exe -ArgumentList "/k cd /d `"$DIR`" && java -jar eureka-server\target\eureka-server-1.0.0-SNAPSHOT.jar"
Start-Sleep -Seconds 5

Write-Host "[2/5] Levantando ms-clientes (8081)..." -ForegroundColor Green
Start-Process cmd.exe -ArgumentList "/k cd /d `"$DIR`" && java -jar ms-clientes\target\ms-clientes-1.0.0-SNAPSHOT.jar"
Start-Sleep -Seconds 3

Write-Host "[3/5] Levantando ms-localizaciones (8083)..." -ForegroundColor Green
Start-Process cmd.exe -ArgumentList "/k cd /d `"$DIR`" && java -jar ms-localizaciones\target\ms-localizaciones-1.0.0-SNAPSHOT.jar"
Start-Sleep -Seconds 3

Write-Host "[4/5] Levantando ms-premios (8082)..." -ForegroundColor Green
Start-Process cmd.exe -ArgumentList "/k cd /d `"$DIR`" && java -jar ms-premios\target\ms-premios-1.0.0-SNAPSHOT.jar"
Start-Sleep -Seconds 3

Write-Host "[5/5] Levantando API Gateway (8080)..." -ForegroundColor Green
Start-Process cmd.exe -ArgumentList "/k cd /d `"$DIR`" && java -jar api-gateway\target\api-gateway-1.0.0-SNAPSHOT.jar"

Write-Host ""
Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host "Listo. Todos los servicios iniciados en ventanas independientes." -ForegroundColor Cyan
Write-Host "=======================================================================" -ForegroundColor Cyan

if ($adbPath) {
    Write-Host ""
    Write-Host "[USB] Monitor automatico de cable USB activo (reaplica adb reverse tcp:8080 al reconectar)." -ForegroundColor Green
    Write-Host "      Presiona Ctrl+C para detener el monitor cuando termines." -ForegroundColor Gray
    while ($true) {
        $deviceLines = & $adbPath devices 2>$null | Select-Object -Skip 1
        foreach ($line in $deviceLines) {
            $parts = $line.Trim() -split "\s+"
            if ($parts.Count -ge 2 -and $parts[1] -eq "device") {
                $serial = $parts[0]
                $revList = & $adbPath -s $serial reverse --list 2>$null
                if (-not ($revList -match "tcp:8080")) {
                    & $adbPath -s $serial reverse tcp:8080 tcp:8080 2>$null
                    if ($LASTEXITCODE -eq 0) {
                        Write-Host "[USB] Tunel adb reverse tcp:8080 restaurado en $serial." -ForegroundColor Green
                    }
                }
            }
        }
        Start-Sleep -Seconds 3
    }
}
