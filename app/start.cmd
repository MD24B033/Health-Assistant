@echo off
rem Double-click to start the Health Timeline server, then open it in the browser.
cd /d "%~dp0"
start "" http://localhost:8787
node server\server.js
pause
