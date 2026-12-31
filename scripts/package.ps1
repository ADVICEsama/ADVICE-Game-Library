param([string]$BuildDir="$env:USERPROFILE\MaoMaoOpenBuild\build",[string]$Dist="$env:USERPROFILE\MaoMaoOpenBuild\dist",[string]$Qt="$env:QT_ROOT",[string]$CrtDir)
$ErrorActionPreference='Stop'
if(!$Qt){$Qt="$env:USERPROFILE\MaoMaoQtSDK\6.8.3\msvc2022_64"}
$root=Split-Path $PSScriptRoot -Parent
[void][IO.Directory]::CreateDirectory($Dist)
if(Get-ChildItem -LiteralPath $Dist -Force|Select-Object -First 1){throw '打包必须使用空目录，避免混入旧数据'}
Copy-Item "$BuildDir/Manager.exe" "$Dist/猫猫游戏库.exe" -Force
Copy-Item "$root/LICENSE" $Dist -Force
Copy-Item "$root/README.md" $Dist -Force
foreach($name in 'BUILD.md','RELEASE.md','images/maomao.svg','images/settings.png','images/desktop.png','releases/v5.0.0-alpha.1.md','releases/v5.0.0-alpha.2.md','releases/v5.0.0-alpha.3.md','releases/v5.0.0-alpha.4.md','releases/v5.0.0-alpha.5.md','releases/v5.0.0-alpha.6.md','releases/v5.0.0-alpha.7.md','releases/v5.0.0-alpha.8.md','releases/v5.0.0-alpha.9.md','releases/v5.0.0-alpha.10.md','releases/v5.0.0-alpha.11.md','releases/v5.0.0-alpha.12.md','releases/v5.0.0-alpha.13.md','releases/v5.0.0-alpha.14.md','releases/v5.0.0-alpha.15.md','releases/v5.0.0-alpha.16.md','releases/v5.0.0-alpha.17.md','releases/v5.0.0-alpha.18.md','releases/v5.1.0-alpha.1.md','releases/v5.1.0-alpha.2.md','releases/v5.1.0-alpha.3.md','releases/v5.1.0-alpha.4.md','releases/v5.1.0-alpha.5.md','releases/v5.1.0-alpha.6.md','server.md'){
    $target=Join-Path "$Dist/docs" $name
    [void][IO.Directory]::CreateDirectory((Split-Path $target -Parent))
    Copy-Item -LiteralPath "$root/docs/$name" -Destination $target
}
$env:PATH="$Qt/bin;$env:PATH"
& "$Qt/bin/windeployqt.exe" --release --no-translations --no-compiler-runtime --no-opengl-sw --qmldir "$root/src" "$Dist/猫猫游戏库.exe"
if($LASTEXITCODE){throw "Qt deployment failed"}
if(!$CrtDir){
    $CrtDir=(Get-Item "${env:ProgramFiles(x86)}/Microsoft Visual Studio/2022/BuildTools/VC/Redist/MSVC/*/x64/Microsoft.VC143.CRT" | Sort-Object FullName -Descending | Select-Object -First 1).FullName
}
if(!$CrtDir -or !(Test-Path "$CrtDir/msvcp140.dll")){throw '请用 -CrtDir 指定 x64 Microsoft.VC143.CRT 目录'}
Copy-Item "$CrtDir/*.dll" $Dist -Force
if(Test-Path "$root/THIRD_PARTY_NOTICES.md"){Copy-Item "$root/THIRD_PARTY_NOTICES.md" $Dist -Force}
