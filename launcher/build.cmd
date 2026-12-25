@echo off
setlocal
cd /d "%~dp0"
set "CSC=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%SystemRoot%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%CSC%" (echo .NET Framework 4.8 compiler not found. & exit /b 1)
if not exist payload.zip (echo Missing generated payload.zip. & exit /b 1)
"%CSC%" /nologo /codepage:65001 /target:winexe /platform:x64 /optimize+ /out:AndroidWiFiControl.exe /reference:System.Windows.Forms.dll /reference:System.IO.Compression.dll /resource:payload.zip,SuitePayload.zip Launcher.cs
exit /b %ERRORLEVEL%
