@echo off
chcp 65001 >nul
cd /d "%~dp0"
powershell -NoExit -ExecutionPolicy Bypass -File ".\server.ps1" -Port 8769 -OpenBrowser
