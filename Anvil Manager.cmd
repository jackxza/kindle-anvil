@echo off
rem Opens the Anvil Manager window. Double-click this file.
start "" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0anvil-gui.ps1"
