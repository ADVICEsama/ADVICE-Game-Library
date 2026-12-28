@echo off
setlocal
if not defined QT_ROOT set "QT_ROOT=%USERPROFILE%\MaoMaoQtSDK\6.8.3\msvc2022_64"
if not defined VC_ENV set "VC_ENV=%ProgramFiles(x86)%\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
call "%VC_ENV%" >nul
if errorlevel 1 exit /b 1
set "PATH=%QT_ROOT%\bin;%PATH%"
cd /d "%~dp0.."
if not defined BUILD_DIR set "BUILD_DIR=%USERPROFILE%\MaoMaoOpenBuild\build"
cmake -S src -B "%BUILD_DIR%" -G Ninja -DCMAKE_BUILD_TYPE=Release "-DCMAKE_PREFIX_PATH=%QT_ROOT%"
if errorlevel 1 exit /b 1
cmake --build "%BUILD_DIR%" --target Manager StoreTests --parallel 4
if errorlevel 1 exit /b 1
