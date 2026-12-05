@echo off
cd /d "%~dp0"
if not exist "SalamAleikum-projeto.zip" (
  echo Coloque o SalamAleikum-projeto.zip novo nesta pasta primeiro.
  pause
  exit /b
)
if not exist "Godot_v4.3-stable_win64.exe" (
  echo Coloque este arquivo na MESMA pasta do Godot_v4.3-stable_win64.exe e do SalamAleikum-projeto.zip
  pause
  exit /b
)
echo Apagando a versao antiga do jogo (so a pasta SalamAleikum)...
if exist "SalamAleikum" rmdir /s /q "SalamAleikum"
call "%~dp0abrir-jogo.bat"
