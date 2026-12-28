# 本地构建与验收

使用 PowerShell 7。先把源码复制到不含空格和非 ASCII 字符的独立短路径，避免 Android 和 Ninja 工具处理路径时出错。不要与现用管理端、正式签名或游戏库混放。下面的命令均在源码根目录执行。

## Windows x64

安装 Visual Studio 2022 Build Tools 和 C++ 桌面工具链、Windows SDK、CMake 3.21+、Ninja、Qt 6.8.3 MSVC 2022 x64（含 qtimageformats） 及 Microsoft.Web.WebView2 1.0.4443.33 原生 SDK。WebView2 默认查找用户的 .nuget/packages 目录，可在 CMake 配置时传 WEBVIEW 指向包的 build/native。Qt 默认安装在用户目录 MaoMaoQtSDK/6.8.3/msvc2022_64，可通过 QT_ROOT 修改。非默认 VS 路径需设置 VC_ENV 指向 vcvars64.bat，打包时传 -CrtDir 指向 x64/Microsoft.VC143.CRT。

```powershell
$env:BUILD_DIR = Join-Path $env:USERPROFILE 'MaoMaoBuildClean'
$dist = Join-Path $env:USERPROFILE 'MaoMaoDistClean'
./scripts/build.cmd
if ($LASTEXITCODE) { throw 'Build failed' }
./scripts/package.ps1 -BuildDir $env:BUILD_DIR -Dist $dist
./scripts/smoke.ps1 -Dist $dist
```

为每次构建选择独立的空输出目录。手动执行打包脚本后请检查产物，测试时需保留仓库中的 src/app.png。Windows 只有一个桌面程序，依赖同级 DLL、插件和 QML，请保留目录结构。应用内只导出 .mmcards 文件。smoke.ps1 复制构建产物到新的临时路径，以软件渲染测试建库、复制、重名保护、导出、拖入、解锁及本地重开。测试路径会打印到终端并保留供排查。测试口令只用于虚构数据。

## Android

需要 Qt 6.8.3 的 msvc2022_64、android_arm64_v8a 和 android_armv7，各架构都安装 qtimageformats，默认目录为用户目录下 MaoMaoQtSDK/6.8.3。可用 QT 指定此版本目录。准备 MAOMAO_ANDROID 指向工具目录，内含 jdk、sdk，后者包含 platforms/android-35、build-tools/35.0.0、android-ndk-r27c。使用本地独立密钥，别名 viewer。仅在构建进程中提供 MAOMAO_KEYSTORE 文件路径和 MAOMAO_SIGN_PASSWORD。不要将密钥、口令或签名日志写入源码。自动构建与正式签名步骤见 [发布流程](RELEASE.md)。

```powershell
$env:JAVA_HOME = Join-Path $env:MAOMAO_ANDROID 'jdk'
$env:ANDROID_SDK_ROOT = Join-Path $env:MAOMAO_ANDROID 'sdk'
$env:ANDROID_HOME = $env:ANDROID_SDK_ROOT
./android-build.cmd arm64-v8a android_arm64_v8a
if ($LASTEXITCODE) { throw 'ARM64 build failed' }
./android-build.cmd armeabi-v7a android_armv7
if ($LASTEXITCODE) { throw 'ARMv7 build failed' }
./打包安卓.ps1 -Rebuild -Manifest (Resolve-Path ./scripts/empty.qrc).Path -OutputDirectory (Join-Path $env:USERPROFILE 'MaoMaoApkClean')
```

在真机上验证冷启动、从其他应用打开、已运行时再次导入、错误口令、重启、切换库和图片分享。测试签名与正式签名分开。正式发布前还要在无开发工具的 Windows 环境检查 DLL、图形后端与证书提示，核实第三方声明和资源许可。
