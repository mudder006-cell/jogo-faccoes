@echo off
cd /d "%~dp0"
set "URL=https://raw.githubusercontent.com/mudder006-cell/jogo-faccoes/jogar"
echo Procurando versao nova do jogo...
powershell -NoProfile -Command "try { (Invoke-WebRequest -UseBasicParsing %URL%/versao.txt -TimeoutSec 15).Content.Trim() | Set-Content -Encoding ascii versao-nova.txt } catch { exit 1 }"
if errorlevel 1 goto semrede
fc /b versao-nova.txt versao.txt >nul 2>&1
if not errorlevel 1 goto jatem
echo Baixando a versao nova...
powershell -NoProfile -Command "try { Invoke-WebRequest -UseBasicParsing %URL%/SalamAleikum-projeto.zip -OutFile SalamAleikum-novo.zip -TimeoutSec 180 } catch { exit 1 }"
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
echo Nao consegui baixar agora. Abrindo a versao que ja esta no PC.
if exist SalamAleikum-novo.zip del SalamAleikum-novo.zip
:abrir
if exist versao-nova.txt del versao-nova.txt
call "%~dp0abrir-jogo.bat"
