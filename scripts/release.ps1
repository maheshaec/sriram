param([ValidateSet('both','admin','customer')][string]$Flavor='both',[switch]$Resume)
$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
if(Test-Path '.tools\flutter\bin\flutter.bat'){
    $env:Path="$(Get-Location)\.tools\flutter\bin;$env:Path"
    $env:PUB_CACHE=Join-Path (Get-Location) '.tools\pub'
}
$env:FLUTTER_SUPPRESS_ANALYTICS='true'
if(!$env:ANDROID_HOME){$env:ANDROID_HOME="$env:LOCALAPPDATA\Android\Sdk"}
if(!(Test-Path .signing\greenstar-upload.p12)){throw 'Supply the original Green Star key or run scripts/signing.ps1 once for a new application.'}
. .\scripts\signing.ps1
if(!(Test-Path dist)){New-Item -ItemType Directory dist | Out-Null}
$roles=if($Flavor -eq 'both'){@('admin','customer')}else{@($Flavor)}
foreach($kind in @('apk','appbundle')){
    foreach($role in $roles){
        $config=Get-Content -Raw -LiteralPath "config\$role.json"|ConvertFrom-Json
        if(!$config.PROJECT_ID -or !$config.WEB_ID -or !$config.API_KEY -or !$config.APP_ID){throw "Incomplete Firebase config for $role"}
        $extension=if($kind -eq 'apk'){'apk'}else{'aab'}
        if($Resume -and (Test-Path "dist\Green-Star-$role.$extension")){continue}
        # Flutter regenerates the Android plugin list for release here.
        flutter.bat --no-version-check build $kind --release --flavor $role "--dart-define-from-file=config/$role.json"
        if($LASTEXITCODE){throw "Build failed for $role $kind"}
        $source=if($kind -eq 'apk'){"build\app\outputs\flutter-apk\app-$role-release.apk"}else{"build\app\outputs\bundle\${role}Release\app-$role-release.aab"}
        Copy-Item -LiteralPath $source -Destination "dist\Green-Star-$role.$extension"
    }
}
Get-FileHash -Path dist\*.apk,dist\*.aab | Select-Object Algorithm,Hash,Path
