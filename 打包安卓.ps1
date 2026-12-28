param([Parameter(Mandatory)][string]$Manifest,[switch]$Rebuild,[string]$OutputDirectory)
function Write-ExportStage([int]$Percent){[Console]::Out.WriteLine("MAOMAO_PROGRESS $Percent")}
$ErrorActionPreference='Stop'
$qt=if($env:QT){$env:QT}else{"$env:USERPROFILE/MaoMaoQtSDK/6.8.3"}
$stage=$PSScriptRoot
$tools=$env:MAOMAO_ANDROID
if(!$tools){throw "Set MAOMAO_ANDROID to the directory with sdk and jdk"}
$sdk=if($env:ANDROID_SDK_ROOT){$env:ANDROID_SDK_ROOT}else{"$tools/sdk"}
$jdk=if($env:JAVA_HOME){$env:JAVA_HOME}else{"$tools/jdk"}
$ndk=if($env:ANDROID_NDK_ROOT){$env:ANDROID_NDK_ROOT}else{"$sdk/android-ndk-r27c"}
$bt="$sdk/build-tools/35.0.0"
$api="$sdk/platforms/android-35/android.jar"
$java="$jdk/bin/java.exe"
$strip="$ndk/toolchains/llvm/prebuilt/windows-x86_64/bin/llvm-strip.exe"
$Manifest=(Resolve-Path -LiteralPath $Manifest).Path
if(!$OutputDirectory){
    $location=Join-Path $PSScriptRoot 'library.path'
    $parent=if(Test-Path -LiteralPath $location){Split-Path -Parent ([IO.File]::ReadAllText($location).Trim())}else{Split-Path -Parent $PSScriptRoot}
    $OutputDirectory=Join-Path $parent '导出成品'
    [void][IO.Directory]::CreateDirectory($OutputDirectory)
}
[void][IO.Directory]::CreateDirectory($OutputDirectory)
$out=[IO.Path]::Combine([IO.Path]::GetFullPath($OutputDirectory),"ADVICE-Game-Library-Android-V5.apk")
$base="$PSScriptRoot/Android.runtime.apk"
$abis=@('arm64-v8a','armeabi-v7a')
$tempBase=$PSScriptRoot
$root=Join-Path $tempBase ('pack-'+[guid]::NewGuid().ToString('N'))
foreach($name in 'res','dex','classes','libs'){[void](New-Item -ItemType Directory "$root/$name" -Force)}
function Assert-Step([string]$n){if($LASTEXITCODE){throw "$n failed ($LASTEXITCODE)"}}
function Add-File($zip,$src,[string]$name){
    [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$src,$name,[IO.Compression.CompressionLevel]::Optimal)
}
$version=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()-1500000000
Push-Location $root
try{
    Write-ExportStage 5
    $android="$PSScriptRoot/src/android"
    $qtJava="$qt/android_arm64_v8a/src/android/java"
    $deploy="$stage/mobile-arm64-v8a/android-build"
    Copy-Item -Path "$qtJava/res/*" -Destination res -Recurse
    Copy-Item -Path "$android/res/*" -Destination res -Recurse -Force
    $androidManifest=[IO.File]::ReadAllText("$android/AndroidManifest.xml").Replace('android:versionCode="40100"',('android:versionCode="'+$version+'"'))
    [IO.File]::WriteAllText("$root/AndroidManifest.xml",$androidManifest)
    [xml]$libs=Get-Content "$deploy/res/values/libs.xml" -Raw
    foreach($abi in $abis[1..($abis.Count-1)]){
        [xml]$other=Get-Content "$stage/mobile-$abi/android-build/res/values/libs.xml" -Raw
        foreach($array in $other.resources.array){
            $dest=$libs.SelectSingleNode("//array[@name='$($array.name)']")
            foreach($entry in $array.SelectNodes('item')){[void]$dest.AppendChild($libs.ImportNode($entry,$true))}
        }
    }
    $libs.Save("$root/res/values/libs.xml")
    & "$bt/aapt2.exe" compile --dir res -o res.zip;Assert-Step 'compile resources'
    & "$bt/aapt2.exe" link -I $api --manifest AndroidManifest.xml -o unsigned.apk res.zip;Assert-Step 'link resources'
    Write-ExportStage 17
    $nativeChanged=$false
    foreach($abi in $abis){
        $appLib=Get-Item -LiteralPath "$stage/mobile-$abi/android-build/libs/$abi/libMaoMao_$abi.so"
        if(!(Test-Path $base) -or $appLib.LastWriteTimeUtc -gt (Get-Item $base).LastWriteTimeUtc){$nativeChanged=$true}
    }
    if(!$nativeChanged){
        $built=(Get-Item -LiteralPath $base).LastWriteTimeUtc
        foreach($file in @(Get-Item -LiteralPath $PSCommandPath)+@(Get-ChildItem -LiteralPath $android -Filter *.java -File)){
            if($file.LastWriteTimeUtc -gt $built){$nativeChanged=$true}
        }
    }
    if($Rebuild -or $nativeChanged){
        $jars=@(Get-ChildItem "$deploy/libs" -File -Filter *.jar|ForEach-Object FullName)
        $src=@(Get-ChildItem "$qtJava/src" -Recurse -Filter *.java|ForEach-Object FullName)
        $src+="$android/RemoteImage.java"
        $src+="$android/LegacyRecords.java"
        $src+="$android/ViewerActivity.java"
        $src+="$android/CardCrypto.java"
        $src+="$android/LocalVault.java"
        $src+="$android/PosterProvider.java"
        & "$jdk/bin/javac.exe" -encoding UTF-8 --release 8 -classpath (($jars+@($api))-join ';') -d classes @src;Assert-Step 'Qt Java bindings'
        $classes=@(Get-ChildItem classes -Recurse -Filter *.class|ForEach-Object FullName)
        & $java -cp "$bt/lib/d8.jar" com.android.tools.r8.D8 --release --min-api 26 --lib $api --output dex @classes @jars;Assert-Step 'Qt DEX'
        $z=[IO.Compression.ZipFile]::Open("$root/runtime.apk",'Create')
        try{
            Add-File $z "$root/dex/classes.dex" 'classes.dex'
            Add-File $z "$deploy/assets/android_rcc_bundle.rcc" 'assets/android_rcc_bundle.rcc'
            foreach($abi in $abis){
                $folder="$stage/mobile-$abi/android-build/libs/$abi"
                foreach($lib in Get-ChildItem $folder -File -Filter '*.so'){
                    if($lib.Name -match 'qmltooling|imageformats_(qicns|qtga|qtiff|qwbmp|qico)_'){continue}
                    $dest="$root/libs/$($lib.Name)"
                    & $strip --strip-unneeded -o $dest $lib.FullName;Assert-Step 'strip'
                    Add-File $z $dest "lib/$abi/$($lib.Name)"
                }
            }
        }finally{$z.Dispose()}
        Copy-Item "$root/runtime.apk" $base -Force
    }
    Write-ExportStage 24
    $z=[IO.Compression.ZipFile]::Open("$root/unsigned.apk",'Update')
    try{
        $zip=[IO.Compression.ZipFile]::OpenRead($base)
        try{
            foreach($item in $zip.Entries){
                $new=$z.CreateEntry($item.FullName,[IO.Compression.CompressionLevel]::Optimal)
                $inputStream=$item.Open();$outputStream=$new.Open()
                try{$inputStream.CopyTo($outputStream)}finally{$inputStream.Dispose();$outputStream.Dispose()}
            }
        }finally{$zip.Dispose()}
        [xml]$assets=Get-Content -LiteralPath $Manifest -Raw -Encoding utf8
        Write-ExportStage 40
        $index=0
        $total=@($assets.RCC.qresource.file).Count
        foreach($file in $assets.RCC.qresource.file){
            $index++
            if($index % 150 -eq 0){Write-ExportStage (40+[Math]::Floor(37*$index/$total))}
            $n=$file.alias
            $entryPath=[IO.Path]::GetFullPath($file.InnerText,[IO.Path]::GetDirectoryName($Manifest))
            if($n -cnotmatch '^(data/games\.js|assets/qq-\d+\.png|media/(thumb|full)/[a-zA-Z0-9_-]+\.webp)$'){throw "Unknown public file $n"}
            if($n -eq 'data/games.js'){
                $text=[IO.File]::ReadAllText($entryPath)
                if($text -match '"(localPreview|apiKey|aiPending|adminNote|legacyFile|sourceUrl)"\s*:'){throw 'private data'}
            }
            Add-File $z $entryPath "assets/viewer/$n"
        }
        foreach($part in 'assets/viewer/data/games.js','assets/android_rcc_bundle.rcc','classes.dex','AndroidManifest.xml'){
            if(!$z.GetEntry($part)){throw "Missing $part"}
        }
        foreach($abi in $abis){if(!$z.GetEntry("lib/$abi/libMaoMao_$abi.so") -or !$z.GetEntry("lib/$abi/libplugins_imageformats_qwebp_$abi.so")){throw $abi}}
    }finally{$z.Dispose()}
    Write-ExportStage 78
    & "$bt/zipalign.exe" -f -P 16 4 unsigned.apk aligned.apk;Assert-Step 'align'
    Write-ExportStage 82
    $key=$env:MAOMAO_KEYSTORE
    if(!$key -or !$env:MAOMAO_SIGN_PASSWORD){throw "Configure a local signing key and password"}
    & $java -jar "$bt/lib/apksigner.jar" sign --v4-signing-enabled false --ks $key --ks-key-alias viewer --ks-pass env:MAOMAO_SIGN_PASSWORD --out signed.apk aligned.apk;Assert-Step 'sign'

    Write-ExportStage 90
    & $java -jar "$bt/lib/apksigner.jar" verify --verbose signed.apk;Assert-Step 'signature'
    & "$bt/zipalign.exe" -c -P 16 4 signed.apk;Assert-Step 'alignment'
    Write-ExportStage 97
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out))
    $next=$out+'.'+[guid]::NewGuid().ToString('N')+'.next'
    try{
        [IO.File]::Copy("$root/signed.apk",$next,$false)
        [IO.File]::Move($next,$out,$true)
    }finally{if([IO.File]::Exists($next)){[IO.File]::Delete($next)}}
    Write-ExportStage 100
    Get-Item -LiteralPath $out|Select-Object FullName,Length
}finally{

    Pop-Location
    $dir=Get-Item -LiteralPath $root
    if($dir.Parent.FullName -eq [IO.Path]::GetFullPath($tempBase) -and $dir.Name -match '^pack-[0-9a-f]{32}$' -and !($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)){
        Remove-Item -LiteralPath $dir.FullName -Recurse -Force
    }
}
