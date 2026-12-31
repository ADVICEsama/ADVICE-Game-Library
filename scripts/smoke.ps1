param([Parameter(Mandatory)][string]$Dist,[string]$Artifacts)
$ErrorActionPreference='Stop'
$workspace=Join-Path ([IO.Path]::GetTempPath()) ("MaoMaoTest-"+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($workspace)
$homeDir=Join-Path $workspace 'app'
Copy-Item -LiteralPath (Resolve-Path $Dist).Path -Destination $homeDir -Recurse
$manager=Join-Path $homeDir '猫猫游戏库.exe'
$viewer=$manager
function Invoke-ViewerTest([string]$Application,[string[]]$Flags){
    $start=[Diagnostics.ProcessStartInfo]::new($Application)
    $start.UseShellExecute=$false
    $start.WorkingDirectory=Split-Path $Application -Parent
    $start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
    $start.Environment['MAOMAO_TEST_PASSWORD']='demo-500'
    $start.Environment['QT_QUICK_BACKEND']='software'
    $start.Environment['TEMP']=$workspace
    $start.Environment['TMP']=$workspace
    foreach($option in $Flags){$start.ArgumentList.Add($option)}
    $child=[Diagnostics.Process]::Start($start)
    if(!$child.WaitForExit(90000)){$child.Kill($true);throw "Timeout $Flags"}
    if($child.ExitCode){throw "Test failed $($child.ExitCode) $Flags"}
    Write-Output "PASS $($Flags[0]) $($Flags[1])"
}
"Fixture directory $workspace"
Invoke-ViewerTest $manager @('--qa-library',"$workspace/libs")
Invoke-ViewerTest $manager @('--qa-export','--cards','--destination',"$workspace/out",'--library',"$workspace/libs/Demo")
$pack=(Get-Item "$workspace/out/*.mmcards").FullName
if(!$pack -or @(Get-ChildItem "$workspace/out" -File).Count -ne 1){throw 'Expected one encrypted card package'}
foreach($obsolete in 'tools/rcc.exe','ViewerShell.apk','Viewer.runtime','Viewer.exe'){
    if(Test-Path "$homeDir/$obsolete"){throw "Unexpected viewer component $obsolete"}
}
Invoke-ViewerTest $manager @('--qa','--design','--return-tour','--library',"$workspace/libs/Demo")
Invoke-ViewerTest $viewer @('--bench','--design','--return-tour','--site',"$workspace/libs/Demo/site")
Invoke-ViewerTest $manager @('--qa','--design','--sidebar-tour','--library',"$workspace/libs/Demo")
Invoke-ViewerTest $manager @('--qa','--design','--settings-tour','--library',"$workspace/libs/Demo")
Invoke-ViewerTest $manager @('--qa','--design','--export-ui','--export-layout','--library',"$workspace/libs/Demo")
Invoke-ViewerTest $manager @('--qa','--design','--export-ui','--library',"$workspace/libs/Demo")
Invoke-ViewerTest $viewer @('--bench','--qa-home-viewer','--qa-consent',$pack,'--qa-drop')
Invoke-ViewerTest $viewer @('--bench','--qa-home-drop',$pack,'--qa-incoming')
Invoke-ViewerTest $viewer @('--bench','--qa-home-drop',"$workspace/out",'--qa-incoming')
Invoke-ViewerTest $viewer @('--bench','--qa-home-drop',"$workspace/libs/Demo",'--qa-preview-site',"$workspace/libs/Demo/site")
Invoke-ViewerTest $manager @('--qa-home-drop',"$workspace/libs/Demo/data",'--qa-right',"$workspace/libs/Demo")
Invoke-ViewerTest $manager @('--qa-home-drop',"$workspace/libs",'--qa-right',"$workspace/libs/Demo",'--qa-multiple')
Invoke-ViewerTest $viewer @($pack,'--bench','--qa-incoming')
Invoke-ViewerTest $viewer @('--bench','--site',"$workspace/libs/Demo/site",'--qa-consent',$pack,'--qa-drop')
Invoke-ViewerTest $viewer @('--bench','--qa-consent',$pack,'--qa-drop')
Invoke-ViewerTest $viewer @('--bench','--qa-local',$pack)
Invoke-ViewerTest $viewer @('--bench','--qa-shelf')
Invoke-ViewerTest $viewer @('--bench','--mobile','--qa-shelf')
Invoke-ViewerTest $viewer @('--bench','--mobile','--qa-edit',$pack)
Invoke-ViewerTest $viewer @('--bench','--favorite-keys','--design','--site',"$workspace/libs/Demo/site")
Invoke-ViewerTest $viewer @('--bench','--design','--turn-tour','--site',"$workspace/libs/Demo/site")
Invoke-ViewerTest $viewer @('--bench','--design','--mobile','--detail-tour','--site',"$workspace/libs/Demo/site")
foreach($tour in '--menu-tour','--motion-tour','--profile-tour','--reverse-tour'){
    $options=@('--bench',$tour,'--design','--site',"$workspace/libs/Demo/site")
    if($tour -in '--menu-tour','--motion-tour'){Invoke-ViewerTest $viewer $options}
    if($tour -ne '--menu-tour'){Invoke-ViewerTest $viewer ($options + '--mobile')}
}
Invoke-ViewerTest $viewer @('--bench','--qa-notice')
Invoke-ViewerTest $viewer @('--bench','--qa-notice','--mobile')
if($Artifacts){
    [void][IO.Directory]::CreateDirectory($Artifacts)
    Copy-Item -LiteralPath $pack -Destination "$Artifacts/Demo.mmcards" -ErrorAction Stop
}
$beforeHash=(Get-FileHash -LiteralPath $pack).Hash
Copy-Item -LiteralPath $pack -Destination "$workspace/alias.mmpack"
foreach($ext in 'mmcards','mmpack'){
    $inputPack=if($ext -eq 'mmcards'){$pack}else{"$workspace/alias.mmpack"}
    $target="$workspace/edit/$ext"
    Invoke-ViewerTest $manager @('--qa-home-drop',$inputPack,'--qa-right',$target,'--qa-pack-source')
    $editable=Get-Content "$target/data/games.json" -Raw | ConvertFrom-Json
    $original=Get-Content "$workspace/libs/Demo/data/games.json" -Raw | ConvertFrom-Json
    if(!$editable.games.Count -or ($editable.games.id -join ',') -ne ($original.games.id -join ',') -or
        (Get-FileHash -LiteralPath $inputPack).Hash -ne $beforeHash){throw 'Public package import mismatch'}
}
Invoke-ViewerTest $manager @('--qa-export','--cards','--destination',"$workspace/reexport",'--library',"$workspace/edit/mmcards")
if(!(Test-Path "$workspace/reexport/*.mmcards")){throw 'Re-export of imported source failed'}
# A second, private fixture is never copied to the release folder.
$other="$workspace/libs/Copy"
[void][IO.Directory]::CreateDirectory("$other/site/assets")
Copy-Item "$PSScriptRoot/../src/app.png" "$other/site/assets/qq-123456.png"
@{
    profile=@{title='Fixture';about="Example`nLibrary";notice='Example notice';disclaimer='Example terms';adultOnly=$true;groups=@('123456');qr=@('123456')}
    drives=@{quark='https://pan.quark.cn/';code='fixture'}
}|ConvertTo-Json -Depth 5|Set-Content "$other/data/settings.json" -Encoding utf8NoBOM
Invoke-ViewerTest $manager @('--qa-export','--cards','--destination',"$workspace/private",'--library',$other)
$fixture=(Get-Item "$workspace/private/*.mmcards").FullName
Invoke-ViewerTest $viewer @('--bench','--qa-profile',$fixture,'--qa-clean',$pack)
Invoke-ViewerTest $manager @('--qa-first-run',"$workspace/fresh")
if(!(Test-Path "$homeDir/profile.png")){throw 'Settings did not open'}
