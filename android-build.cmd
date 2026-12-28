@echo off
setlocal
if not defined VC_ENV set "VC_ENV=%ProgramFiles(x86)%\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
call "%VC_ENV%" >nul
if errorlevel 1 exit /b 1
if not defined QT set "QT=%USERPROFILE%\MaoMaoQtSDK\6.8.3"
set "HOST=%QT%\msvc2022_64"
set "PATH=%HOST%\bin;%JAVA_HOME%\bin;%PATH%"
if not defined ANDROID_NDK_ROOT set "ANDROID_NDK_ROOT=%ANDROID_SDK_ROOT%\android-ndk-r27c"
cd /d "%~dp0"
set "ABI=%1"
set "SDK=%2"
set "BUILD=mobile-%ABI%"
cmake -S src -B %BUILD% -G Ninja -DCMAKE_BUILD_TYPE=Release "-DCMAKE_TOOLCHAIN_FILE=%QT%/%SDK%/lib/cmake/Qt6/qt.toolchain.cmake" "-DQT_HOST_PATH=%HOST%" "-DANDROID_SDK_ROOT=%ANDROID_SDK_ROOT%" "-DANDROID_NDK_ROOT=%ANDROID_NDK_ROOT%" "-DCMAKE_ANDROID_NDK=%ANDROID_NDK_ROOT%" -DANDROID_ABI=%ABI% -DANDROID_PLATFORM=android-26 -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON
if errorlevel 1 exit /b 1
cmake --build %BUILD% --target MaoMao_prepare_apk_dir --parallel 3
if errorlevel 1 exit /b 1
cd %BUILD%
androiddeployqt --input android-MaoMao-deployment-settings.json --output android-build --aux-mode --release --android-platform android-35
if errorlevel 1 exit /b 1
