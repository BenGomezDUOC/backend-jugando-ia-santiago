@echo off
setlocal enabledelayedexpansion
title Aprendo con IA en Santiago - Backend (Microservicios + Eureka + Gateway)
cls
echo =======================================================================
echo   Iniciando Arquitectura Completa de Microservicios (5 Componentes)
echo =======================================================================
echo.
echo Componentes y Puertos:
echo   1. Eureka Server   : http://localhost:8761  (Service Discovery)
echo   2. API Gateway     : http://localhost:8080  (Puerta de Enlace Global)
echo   3. ms-clientes     : http://localhost:8081  (Identidad y Usuarios)
echo   4. ms-premios      : http://localhost:8082  (Gamificacion y Recompensas)
echo   5. ms-localizaciones: http://localhost:8083 (POIs, Capsulas e Imagenes)
echo.
echo NOTA: La aplicacion Android se conecta directamente al API Gateway (8080).
echo Requiere MySQL en puerto 3306 (o variable MYSQL_PORT).
echo =======================================================================
echo.

set "DIR=%~dp0"
cd /d "%DIR%"

REM 1) Verificar si falta algun JAR o si se solicito recompilar (--compilar)
set "FALTA_JAR=0"
if /I "%~1"=="--compilar" set "FALTA_JAR=1"
if not exist "eureka-server\target\eureka-server-1.0.0-SNAPSHOT.jar" set "FALTA_JAR=1"
if not exist "ms-clientes\target\ms-clientes-1.0.0-SNAPSHOT.jar" set "FALTA_JAR=1"
if not exist "ms-localizaciones\target\ms-localizaciones-1.0.0-SNAPSHOT.jar" set "FALTA_JAR=1"
if not exist "ms-premios\target\ms-premios-1.0.0-SNAPSHOT.jar" set "FALTA_JAR=1"
if not exist "api-gateway\target\api-gateway-1.0.0-SNAPSHOT.jar" set "FALTA_JAR=1"

if "%FALTA_JAR%"=="1" (
    echo [0/5] Faltan archivos JAR en target\ ^(o se solicito recompilar^). Compilando con Maven...
    call "%DIR%mvnw.cmd" clean package -DskipTests
    if errorlevel 1 (
        echo.
        echo [ERROR] No se pudieron generar los archivos JAR con Maven.
        pause
        exit /b 1
    )
    echo.
)

REM 2) Verificar si MySQL escucha en el puerto configurado
set "DB_PORT=%MYSQL_PORT%"
if "%DB_PORT%"=="" set "DB_PORT=3306"
netstat -ano | findstr /R ":%DB_PORT% .*LISTENING" >nul
if errorlevel 1 (
    echo [AVISO] No se detecta MySQL escuchando en el puerto %DB_PORT%.
    echo         Asegurate de iniciar MySQL ^(XAMPP o servicio^) para que los microservicios no fallen.
    echo.
)

REM 3) Configurar adb reverse tcp:8080 tcp:8080 automaticamente si hay telefono Android conectado
set "ADB_EXE="
where adb >nul 2>&1
if not errorlevel 1 (
    set "ADB_EXE=adb"
) else if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" (
    set "ADB_EXE=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
)

if defined ADB_EXE (
    for /f "skip=1 tokens=1,2" %%A in ('"%ADB_EXE%" devices 2^>nul') do (
        if "%%B"=="device" (
            "%ADB_EXE%" -s %%A reverse tcp:8080 tcp:8080 >nul 2>&1
            if not errorlevel 1 (
                echo [USB] Tunel adb reverse tcp:8080 configurado en %%A.
            )
        )
    )
)

echo [1/5] Levantando Eureka Server (8761)...
start "Eureka Server (8761)" cmd /k "cd /d "%DIR%" && java -jar eureka-server\target\eureka-server-1.0.0-SNAPSHOT.jar"

ping 127.0.0.1 -n 6 >nul

echo [2/5] Levantando ms-clientes (8081)...
start "ms-clientes (8081)" cmd /k "cd /d "%DIR%" && java -jar ms-clientes\target\ms-clientes-1.0.0-SNAPSHOT.jar"

ping 127.0.0.1 -n 4 >nul

echo [3/5] Levantando ms-localizaciones (8083)...
start "ms-localizaciones (8083)" cmd /k "cd /d "%DIR%" && java -jar ms-localizaciones\target\ms-localizaciones-1.0.0-SNAPSHOT.jar"

ping 127.0.0.1 -n 4 >nul

echo [4/5] Levantando ms-premios (8082)...
start "ms-premios (8082)" cmd /k "cd /d "%DIR%" && java -jar ms-premios\target\ms-premios-1.0.0-SNAPSHOT.jar"

ping 127.0.0.1 -n 4 >nul

echo [5/5] Levantando API Gateway (8080)...
start "API Gateway (8080)" cmd /k "cd /d "%DIR%" && java -jar api-gateway\target\api-gateway-1.0.0-SNAPSHOT.jar"

echo.
echo =======================================================================
echo Listo. Los 5 servicios se abrieron en ventanas independientes.
echo Para detenerlos, simplemente cierra sus ventanas correspondientes.
echo Tip: Usa "iniciar_servicios.bat --compilar" si cambiaste codigo del backend.
echo =======================================================================
echo.

if not defined ADB_EXE (
    pause
    exit /b 0
)

echo [USB] Monitor automatico de cable USB activo ^(reaplica adb reverse tcp:8080 al reconectar^).
echo       Cierra esta ventana o presiona Ctrl+C cuando termines de probar.
echo.

:usb_watch
for /f "skip=1 tokens=1,2" %%A in ('"%ADB_EXE%" devices 2^>nul') do (
    if "%%B"=="device" (
        "%ADB_EXE%" -s %%A reverse --list 2>nul | findstr /C:"tcp:8080" >nul
        if errorlevel 1 (
            "%ADB_EXE%" -s %%A reverse tcp:8080 tcp:8080 >nul 2>&1
            if not errorlevel 1 (
                echo [USB] Tunel adb reverse tcp:8080 restaurado en %%A.
            )
        )
    )
)
ping 127.0.0.1 -n 4 >nul
goto usb_watch
