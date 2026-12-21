@echo off
rem Startet Rojo fuer dieses Projekt. Fenster offen lassen, solange du in Studio arbeitest.
title Rojo - Fenster offen lassen
cd /d "%~dp0"
set "PATH=%USERPROFILE%\.rokit\bin;%PATH%"
rojo serve
pause
