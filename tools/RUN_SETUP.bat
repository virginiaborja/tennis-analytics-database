@echo off
REM ===========================================================
REM  Professional Tennis Analytics Database - MySQL setup
REM  CSC 5023 Advanced Database Systems
REM
REM  Just double-click this file.
REM  You will be prompted for your MySQL root password.
REM ===========================================================

setlocal
set "MYSQL=C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"
set "HERE=%~dp0"

echo.
echo  Professional Tennis Analytics - MySQL setup
echo  -------------------------------------------
echo.

if not exist "%MYSQL%" (
    echo  ERROR: mysql.exe not found at:
    echo         %MYSQL%
    echo.
    echo  Find it and edit the MYSQL line at the top of this file.
    echo.
    pause
    exit /b 1
)

echo  Enter your MySQL ROOT password when prompted.
echo  Nothing is saved or recorded.
echo.

"%MYSQL%" -u root -p < "%HERE%00_setup_user.sql"

echo.
if errorlevel 1 (
    echo  ---------------------------------------------
    echo   SETUP FAILED - read the error above.
    echo   ERROR 1045 = wrong root password.
    echo  ---------------------------------------------
) else (
    echo  ---------------------------------------------
    echo   SETUP COMPLETE.
    echo   Tell Claude it is done and the build continues.
    echo  ---------------------------------------------
)
echo.
pause
