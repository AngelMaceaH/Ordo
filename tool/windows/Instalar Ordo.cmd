@echo off
setlocal EnableExtensions
title Instalar Ordo
set "SRC=%~dp0Ordo"
set "DEST=%LOCALAPPDATA%\Programs\Ordo"

set "APP="
for /d %%D in ("%SRC%\app-*") do set "APP=%%~nxD"
if not defined APP goto :notExtracted
if not exist "%SRC%\ordo.exe" goto :notExtracted

rem Any Ordo: opening the new one would only show the one already open.
:closed
tasklist /fi "imagename eq ordo.exe" /nh 2>nul | find /i "ordo.exe" >nul
if not errorlevel 1 (
  echo Ordo esta abierto. Cierralo, tambien junto al reloj: clic derecho, "Salir".
  pause
  goto :closed
)

echo Instalando Ordo...
rem What is installed stays until the new version is complete.
robocopy "%SRC%\%APP%" "%DEST%\%APP%.partial" /MIR /R:2 /W:1 /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 goto :failed
if exist "%DEST%\%APP%.old" rd /s /q "%DEST%\%APP%.old"
if exist "%DEST%\%APP%" ren "%DEST%\%APP%" "%APP%.old" || goto :failed
ren "%DEST%\%APP%.partial" "%APP%" || goto :failed
copy /y "%SRC%\ordo.exe" "%DEST%\ordo.exe" >nul || goto :failed

rem Other versions, and the files of 0.1.8, which had no folder of its own.
for /d %%D in ("%DEST%\app-*") do if /i not "%%~nxD"=="%APP%" rd /s /q "%%D" 2>nul
if exist "%DEST%\data" rd /s /q "%DEST%\data" 2>nul
del /q "%DEST%\*.dll" "%DEST%\native_assets.json" 2>nul

rem Also corrects "start with Windows" when it opened Ordo from elsewhere.
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; $exe=[IO.Path]::Combine($env:DEST,'ordo.exe'); $w=New-Object -ComObject WScript.Shell; foreach($d in 'Desktop','Programs'){ $l=$w.CreateShortcut([IO.Path]::Combine([Environment]::GetFolderPath($d),'Ordo.lnk')); $l.TargetPath=$exe; $l.WorkingDirectory=$env:DEST; $l.IconLocation=$exe+',0'; $l.Save() }; $run='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; if((Get-Item $run).GetValue('Ordo')){ Set-ItemProperty $run 'Ordo' ([char]34+$exe+[char]34+' --background') }"
if errorlevel 1 (
  echo Ordo quedo instalado en "%DEST%", pero no se pudo crear el acceso directo.
  pause
)

start "" "%DEST%\ordo.exe"
exit /b 0

:notExtracted
echo Primero descomprime el ZIP: clic derecho, "Extraer todo".
echo Luego abre este archivo desde la carpeta extraida.
pause
exit /b 1

:failed
echo No se pudo instalar. Revisa que haya espacio en el disco e intenta de nuevo.
echo Tus datos se conservan.
pause
exit /b 1
