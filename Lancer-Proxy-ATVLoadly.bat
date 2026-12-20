@echo off
title Proxy Anisette ATVLoadly (Port 6970)
set "PATH=%USERPROFILE%\.local\bin;%PATH%"
cd /d "C:\Users\Yanis\.gemini\antigravity\scratch\NotflixApple\remux-server"
echo Demarrage du proxy Anisette moderne (127.0.0.1:6970) pour ATVLoadly...
uv run python anisette_proxy.py
pause
