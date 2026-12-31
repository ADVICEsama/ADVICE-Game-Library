param([Parameter(Mandatory)][string]$Tag,[switch]$Release)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if($Tag -cnotmatch '^v(5\.\d+\.\d+)(?:-(?:alpha|beta|rc)(?:\.\d+)?)?$'){throw 'Expected v5.x.y or v5.x.y-alpha.1 / beta / rc'}
$version=$Matches[1]
$cmake=Get-Content "$root/src/CMakeLists.txt" -Raw
if(!$cmake.Contains("project(MaoMaoNative VERSION $version LANGUAGES")){throw 'Tag disagrees with CMake'}
[xml]$android=Get-Content "$root/src/android/AndroidManifest.xml" -Raw
if($android.manifest.versionName -ne $version){throw 'Tag disagrees with Android'}
$empty=Get-Content "$root/src/data/games.js" -Raw
if($empty.Trim() -cne 'window.GAME_DATA = {"games":[],"emptyClient":true};'){throw 'Shell must be empty'}
if($Release -and !(Test-Path "$root/docs/releases/$Tag.md" -PathType Leaf)){throw 'Release notes for this tag are missing'}
$tracked=git -C $root -c core.quotepath=false ls-files
if($LASTEXITCODE -or !$tracked){throw 'Cannot inspect source manifest'}
foreach($file in $tracked){
    if($file -match '(?i)(^|/)(games\.json|settings\.json|library\.path|\.env(\..*)?|admin-workspace\.json|[^/]*\.(pfx|pem|dpapi|p12|keystore|key|jks|mmcards|mmpack|db|sqlite3?|runtime|exe|dll|apk|aab|zip|7z|log))$'){throw "Private or generated file $file"}
    if($file -notmatch '\.(png|ico)$'){
        $body=[IO.File]::ReadAllText((Join-Path $root $file))
        if($body -match '(?i)(?:sk-[a-z0-9]{24,}|-----BEGIN (?:RSA |EC )?PRIVATE KEY-----|https?://(?:pan\.baidu\.com|pan\.quark\.cn|drive\.uc\.cn)/s/[A-Za-z0-9_-]+|[a-z]:[\\/]Users[\\/][a-z0-9_-]+[\\/])'){throw "Check personal information in $file"}
    }
}
"OK $Tag / $($tracked.Count) files"
