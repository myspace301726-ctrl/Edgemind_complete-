@echo off
echo ========================================================
echo FinalEdgeMind - Windows Testing Launcher
echo ========================================================
echo.
echo Ensuring Windows Desktop is enabled...
cd /d "%~dp0"
call flutter config --enable-windows-desktop

echo.
echo To test the UI on Windows, we will now launch the app.
echo NOTE: AI functions are mocked via a stub since MediaPipe
echo is configured for Android native in this project.
echo.
call flutter run -d windows
pause
