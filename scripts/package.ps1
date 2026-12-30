$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
if(!(Test-Path dist)){New-Item -ItemType Directory dist|Out-Null}
$inputs=@('README.md','FIREBASE.md','pubspec.yaml','pubspec.lock','analysis_options.yaml','lib','assets','test','integration_test','firebase.json','firestore.rules','firestore.indexes.json','.firebaserc','.gitignore','package.json','package-lock.json','rules','scripts','config/admin.json','config/customer.json','android/gradle','android/gradlew','android/gradlew.bat','android/build.gradle.kts','android/gradle.properties','android/settings.gradle.kts','android/app/build.gradle.kts','android/app/src')
tar.exe -a -cf dist/Green-Star-source.zip --exclude='GeneratedPluginRegistrant.java' $inputs
if($LASTEXITCODE){throw 'Archive creation failed'}
$contents=tar.exe -tf dist/Green-Star-source.zip
if($contents | Select-String -Pattern '(^|/)\.(tools|signing)/|\.dpapi$|\.jks$|\.keystore$|\.p12$|\.log$|local.properties|key.properties|service.account'){throw 'Review the archive before sharing'}
Get-Item dist/Green-Star-source.zip | Select-Object Name,Length
