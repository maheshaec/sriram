$ErrorActionPreference='Stop'
$folder=Join-Path (Split-Path $PSScriptRoot) '.signing'
if(!(Test-Path $folder)){New-Item -ItemType Directory -Path $folder | Out-Null}
$env:GREENSTAR_STORE=Join-Path $folder 'greenstar-upload.p12'
$secret=Join-Path $folder 'password.dpapi'
if(!(Test-Path $secret)){
    if(Test-Path $env:GREENSTAR_STORE){throw 'Restore the original signing password first.'}
    $bytes=New-Object byte[] 36
    $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    $rng.Dispose()
    $password=ConvertTo-SecureString -String ([Convert]::ToBase64String($bytes)) -AsPlainText -Force
    ConvertFrom-SecureString $password | Set-Content -LiteralPath $secret
}
$env:GREENSTAR_PASSWORD=[System.Net.NetworkCredential]::new('',(Get-Content -LiteralPath $secret | ConvertTo-SecureString)).Password
if(!(Test-Path $env:GREENSTAR_STORE)){
    keytool.exe -genkeypair -alias greenstar -keyalg RSA -keysize 3072 -validity 10950 -dname 'CN=Green Star Vegetables,O=Green Star Vegetables,C=IN' -keystore $env:GREENSTAR_STORE -storetype PKCS12 -storepass:env GREENSTAR_PASSWORD
    if($LASTEXITCODE -ne 0){throw 'Signing key generation failed'}
}
keytool.exe -list -v -alias greenstar -keystore $env:GREENSTAR_STORE -storepass:env GREENSTAR_PASSWORD | Select-String -Pattern 'SHA1:|SHA256:'
