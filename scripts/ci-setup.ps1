# Run from a fresh windows-2022 checkout.
$ErrorActionPreference='Stop'
$dir=$env:RUNNER_TEMP
if(!$dir -or !$env:GITHUB_ENV){throw 'Use docs/BUILD.md for a local build'}
$vs=& "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe" -latest -version '[17.0,18.0)' -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if(!$vs){throw 'VS2022 tools missing'}
$crt=Get-Item "$vs/VC/Redist/MSVC/*/x64/Microsoft.VC143.CRT"|Sort-Object FullName -Descending|Select-Object -First 1
if(!$crt){throw 'VC143 CRT missing'}
$env:VC_ENV="$vs/VC/Auxiliary/Build/vcvars64.bat"
$env:JAVA_HOME=$env:JAVA_HOME_17_X64
$env:ANDROID_SDK_ROOT=$env:ANDROID_HOME
$env:ANDROID_NDK_ROOT="$env:ANDROID_HOME/ndk/27.2.12479018"
$env:MAOMAO_ANDROID=$dir
$env:QT="$dir/Qt/6.8.3"
$env:QT_ROOT="$env:QT/msvc2022_64"
$env:BUILD_DIR="$dir/native"
$env:CRT_DIR=$crt.FullName
$env:MAOMAO_OUT="$dir/maomao"
foreach($name in 'VC_ENV','JAVA_HOME','ANDROID_SDK_ROOT','ANDROID_NDK_ROOT','MAOMAO_ANDROID','QT','QT_ROOT','BUILD_DIR','CRT_DIR','MAOMAO_OUT'){
    "$name=$([Environment]::GetEnvironmentVariable($name))"|Add-Content -Encoding utf8 $env:GITHUB_ENV
}
& "$env:ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager.bat" 'platforms;android-35' 'build-tools;35.0.0' 'ndk;27.2.12479018'
if($LASTEXITCODE){throw 'Android SDK installation failed'}
$ver='1.0.4443.33'
$id='microsoft.web.webview2'
$nuget="$env:USERPROFILE/.nuget/packages/$id/$ver"
Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/$id/$ver/$id.$ver.nupkg" -OutFile "$dir/webview.zip" -MaximumRetryCount 3
$digest=[Convert]::ToBase64String([Security.Cryptography.SHA512]::HashData([IO.File]::ReadAllBytes("$dir/webview.zip")))
if($digest -cne 'iNDOkbiSHNefKVZGSZcs6gMuyCIAd874TL/OIjkQV0Bh40VZDe08eBF/DNA1DAWnvnQqpVyHbj2LGdP4NKpwOQ=='){throw 'WebView2 hash mismatch'}
Expand-Archive "$dir/webview.zip" $nuget -Force
python -m pip install aqtinstall==3.3.0
if($LASTEXITCODE){throw 'aqt installation failed'}
foreach($arch in 'win64_msvc2022_64','android_arm64_v8a','android_armv7'){
    $hostOS,$target=if($arch.StartsWith('android')){'all_os','android'}else{'windows','desktop'}
    python -m aqt install-qt $hostOS $target 6.8.3 $arch -m qtimageformats -O "$dir/Qt"
    if($LASTEXITCODE){throw "Qt installation failed for $arch"}
}
foreach($path in "$env:QT_ROOT/bin/androiddeployqt.exe","$env:QT/android_arm64_v8a/src/android/java/src","$env:QT/android_armv7/lib/cmake/Qt6","$nuget/build/native/x64/WebView2LoaderStatic.lib","$env:JAVA_HOME/bin/java.exe"){
    if(!(Test-Path -LiteralPath $path)){throw "Missing tool or dependency $path"}
}
