param(
    [Parameter(Mandatory)][string]$Tag,
    [Parameter(Mandatory)][string]$Output,
    [Parameter(Mandatory)][string]$BuildDir,
    [Parameter(Mandatory)][string]$CrtDir,
    [switch]$Release
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if($Tag -cnotmatch '^v5\.\d+\.\d+(?:-(?:alpha|beta|rc)(?:\.\d+)?)?$'){throw 'Invalid tag'}
$Output=[IO.Path]::GetFullPath($Output)
if(Test-Path $Output){throw 'Select a new output directory'}
$dist="$Output/ADVICE-Game-Library-Desktop"
$assets="$Output/assets"
$tools="$env:JAVA_HOME/bin"
$signer="$env:ANDROID_SDK_ROOT/build-tools/35.0.0/lib/apksigner.jar"
[void][IO.Directory]::CreateDirectory($assets)
$keys="$Output/key-$([guid]::NewGuid().ToString('N')).p12"
try {
    if($Release){
        if(!$env:MAOMAO_KEYSTORE_B64 -or !$env:MAOMAO_SIGN_PASSWORD -or !$env:MAOMAO_SIGNER_SHA256){throw 'Missing release credentials or expected signing fingerprint'}
        [IO.File]::WriteAllBytes($keys,[Convert]::FromBase64String($env:MAOMAO_KEYSTORE_B64))
        $env:MAOMAO_KEYSTORE_B64=$null
    }else{
        $env:MAOMAO_SIGN_PASSWORD=[guid]::NewGuid().ToString('N')
        & "$tools/keytool.exe" -genkeypair -alias viewer -keyalg RSA -keysize 2048 -validity 60 -storetype PKCS12 -keystore $keys -storepass:env MAOMAO_SIGN_PASSWORD -keypass:env MAOMAO_SIGN_PASSWORD -dname 'CN=MaoMao CI Test Only' -noprompt
        if($LASTEXITCODE){throw 'Test key generation failed'}
    }
    $env:MAOMAO_KEYSTORE=$keys
    & "$root/打包安卓.ps1" -Manifest "$root/scripts/empty.qrc" -OutputDirectory "$Output/apk" -Rebuild
}finally{
    $env:MAOMAO_SIGN_PASSWORD=$null
    $env:MAOMAO_KEYSTORE_B64=$null
    $env:MAOMAO_KEYSTORE=$null
    if(Test-Path -LiteralPath $keys){Remove-Item -LiteralPath $keys -Force}
}
$apk=(Get-Item "$Output/apk/*.apk").FullName
$result=& "$tools/java.exe" -jar $signer verify --print-certs $apk
if($LASTEXITCODE){throw 'Invalid APK signature'}
if($Release){
    $expected=$env:MAOMAO_SIGNER_SHA256.Replace(':','').Trim()
    if($expected -notmatch '^[0-9a-f]{64}$' -or !($result -match "^Signer #1 certificate SHA-256 digest: $expected$")){throw 'Unexpected Android signer'}
}
$zip=[IO.Compression.ZipFile]::OpenRead($apk)
try{
    $entries=@($zip.Entries|Where-Object {$_.FullName.StartsWith('assets/viewer/')})
    if($entries.Count -ne 1 -or $entries[0].FullName -cne 'assets/viewer/data/games.js'){throw 'APK contains unexpected data'}
    $reader=[IO.StreamReader]::new($entries[0].Open())
    try{if($reader.ReadToEnd().Trim() -cne 'window.GAME_DATA = {"games":[],"emptyClient":true};'){throw 'APK is not empty'}}finally{$reader.Dispose()}
}finally{$zip.Dispose()}
& "$root/scripts/package.ps1" -Dist $dist -BuildDir $BuildDir -CrtDir $CrtDir
$env:QT_QUICK_BACKEND='software'
Copy-Item -LiteralPath $dist -Destination "$Output/store-check" -Recurse
Copy-Item "$BuildDir/StoreTests.exe" "$Output/store-check/"
& "$Output/store-check/StoreTests.exe"
if($LASTEXITCODE){throw "Store tests failed ($LASTEXITCODE)"}
& "$root/scripts/smoke.ps1" -Dist $dist -Artifacts "$Output/tested"
$label=if($Release){$Tag}else{"$Tag-test"}
Copy-Item "$Output/tested/Demo.mmcards" "$assets/Demo.mmcards"
Copy-Item $apk "$assets/ADVICE-Game-Library-Android-ARM-$label.apk"
Copy-Item "$root/LICENSE","$root/THIRD_PARTY_NOTICES.md" $assets
$archive="$assets/ADVICE-Game-Library-Desktop-Windows-x64-$label.7z"
Push-Location $Output
try{
    & 7z.exe a -t7z -mx=3 $archive 'ADVICE-Game-Library-Desktop'
    if($LASTEXITCODE){throw 'Archive failed'}
    & 7z.exe t $archive
    if($LASTEXITCODE){throw 'Archive damaged'}
}finally{Pop-Location}
$files=@(Get-ChildItem $assets -File|Sort-Object Name)
if($files.Count -ne 5 -or ($files|Where-Object Length -eq 0)){throw 'Unexpected release contents'}
$files|ForEach-Object {"$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant())  $($_.Name)"}|Set-Content -Encoding ascii "$assets/SHA256SUMS.txt"
"Verified outputs $assets"
