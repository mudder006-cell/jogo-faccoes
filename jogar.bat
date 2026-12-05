@echo off
cd /d "%~dp0"
set "URL=https://raw.githubusercontent.com/mudder006-cell/jogo-faccoes/jogar"
if not exist "Godot_v4.3-stable_win64.exe" goto semgodot
if not exist "abrir-jogo.bat" goto semabrir
echo Procurando versao nova do jogo...
call :baixa versao.txt versao-nova.txt
if errorlevel 1 goto semrede
fc /b versao-nova.txt versao.txt >nul 2>&1
if not errorlevel 1 goto jatem
echo Baixando a versao nova...
call :baixa SalamAleikum-projeto.zip SalamAleikum-novo.zip
if errorlevel 1 goto semrede
move /y SalamAleikum-novo.zip SalamAleikum-projeto.zip >nul
if exist "SalamAleikum" rmdir /s /q "SalamAleikum"
move /y versao-nova.txt versao.txt >nul
echo Atualizado.
goto abrir
:jatem
echo Voce ja esta na ultima versao.
goto abrir
:semrede
echo.
echo Nao consegui baixar a versao nova. Tire uma foto desta janela e mande ao Claude.
echo Apertando uma tecla, abro a versao que ja esta no PC.
if exist SalamAleikum-novo.zip del SalamAleikum-novo.zip
pause
goto abrir
:semgodot
echo Falta o Godot_v4.3-stable_win64.exe nesta pasta: %CD%
pause
exit /b
:semabrir
echo Falta o abrir-jogo.bat nesta pasta: %CD%
pause
exit /b
:abrir
if exist versao-nova.txt del versao-nova.txt
call "%~dp0abrir-jogo.bat"
exit /b
:baixa
where curl.exe >nul 2>&1
if not errorlevel 1 (
  curl.exe -fsSL --connect-timeout 15 -o "%~2" "%URL%/%~1"
  if not errorlevel 1 exit /b 0
)
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -UseBasicParsing -Uri ($env:URL + '/%~1') -OutFile '%~2' -TimeoutSec 180 } catch { Write-Host $_.Exception.Message; exit 1 }"
exit /b %errorlevel%
