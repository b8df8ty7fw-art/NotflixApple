@echo off
title Passerelle PINCEFLIX MKV -> Safari
set PATH=%PATH%;%USERPROFILE%\.local\bin
cd /d "%~dp0"
uv run --with av python start_remuxer.py
pause
