# VYC Track Android app: make the upload key (first time only) and sign the app files.
# You type the key password yourself; it is kept only while this window runs and is never written to a file.
# Output: app-release-bundle.aab (upload this to Play Console) and app-release-signed.apk (test copy for a phone),
# plus upload-key-sha256.txt (the key's fingerprint, which Claude puts in the website's app-link file).
$ErrorActionPreference = 'Stop'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Jdk = 'C:\Users\avtra\android-build\jdk\jdk-17.0.21+9\bin'
$Bt = 'C:\Users\avtra\android-build\sdk\build-tools\35.0.0'
$Key = 'C:\Users\avtra\android-build\keys\vyctrack-upload.jks'
$env:JAVA_HOME = Split-Path -Parent $Jdk; $env:PATH = "$Jdk;$env:PATH"   # apksigner needs Java
$Aab = Join-Path $Here 'app\build\outputs\bundle\release\app-release.aab'
$Apk = Join-Path $Here 'app\build\outputs\apk\release\app-release-unsigned.apk'
foreach ($f in @($Aab, $Apk, "$Jdk\keytool.exe", "$Jdk\jarsigner.exe", "$Bt\apksigner.bat", "$Bt\zipalign.exe")) {
  if (-not (Test-Path $f)) { Write-Host "Missing: $f. Nothing was changed. Tell Claude."; Read-Host 'Press Enter to close'; exit 1 }
}
function Read-Secret([string]$prompt) {
  $s = Read-Host -AsSecureString $prompt
  [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
}
try {
  if (Test-Path $Key) {
    Write-Host "Using the existing VYC Track upload key."
    $env:VYC_KS_PASS = Read-Secret 'Key password'
  } else {
    Write-Host "Making the VYC Track upload key (first time only)."
    Write-Host "Pick a strong password (6+ characters) and SAVE IT in your password manager. Google cannot recover it."
    $p1 = Read-Secret 'New key password'; $p2 = Read-Secret 'Type it again'
    if ($p1 -ne $p2) { Write-Host 'The two passwords did not match. Nothing was changed.'; Read-Host 'Press Enter to close'; exit 1 }
    if ($p1.Length -lt 6) { Write-Host 'The password must be at least 6 characters. Nothing was changed.'; Read-Host 'Press Enter to close'; exit 1 }
    $env:VYC_KS_PASS = $p1
    & "$Jdk\keytool.exe" -genkeypair -keystore $Key -alias upload -keyalg RSA -keysize 2048 -validity 10000 `
      -dname 'CN=Warner Legacy Holdings LLC, O=Warner Legacy Holdings LLC, L=Palmdale, ST=CA, C=US' `
      -storepass:env VYC_KS_PASS -keypass:env VYC_KS_PASS
    if ($LASTEXITCODE) { throw 'Could not make the key.' }
    Write-Host "Key made: $Key"
  }
  Write-Host '== Signing the Play bundle'
  $OutAab = Join-Path $Here 'app-release-bundle.aab'
  Copy-Item $Aab $OutAab -Force
  & "$Jdk\jarsigner.exe" -keystore $Key -storepass:env VYC_KS_PASS -keypass:env VYC_KS_PASS -sigalg SHA256withRSA -digestalg SHA-256 $OutAab upload | Out-Null
  if ($LASTEXITCODE) { throw 'Signing the bundle failed (wrong password?).' }
  Write-Host '== Signing the test copy'
  $Aligned = Join-Path $Here 'app-release-unsigned-aligned.apk'
  & "$Bt\zipalign.exe" -f -p 4 $Apk $Aligned
  if ($LASTEXITCODE) { throw 'Aligning the test copy failed.' }
  & "$Bt\apksigner.bat" sign --ks $Key --ks-key-alias upload --ks-pass env:VYC_KS_PASS --key-pass env:VYC_KS_PASS --out (Join-Path $Here 'app-release-signed.apk') $Aligned
  if ($LASTEXITCODE) { throw 'Signing the test copy failed (wrong password?).' }
  Write-Host '== Key fingerprint'
  $list = & "$Jdk\keytool.exe" -list -v -keystore $Key -alias upload -storepass:env VYC_KS_PASS
  $sha = ($list | Select-String 'SHA256:').ToString().Split(':',2)[1].Trim()
  Set-Content -Path (Join-Path $Here 'upload-key-sha256.txt') -Value $sha -Encoding ascii
  Write-Host "SHA-256: $sha"
  & "$Jdk\jarsigner.exe" -verify $OutAab | Select-Object -Last 1
  & "$Bt\apksigner.bat" verify (Join-Path $Here 'app-release-signed.apk')
  if ($LASTEXITCODE) { throw 'The signed test copy did not verify.' }
  Write-Host "`nDONE. Tell Claude 'done'."
} catch {
  Write-Host "`nNOT finished: $($_.Exception.Message) Tell Claude."
} finally {
  Remove-Item Env:\VYC_KS_PASS -ErrorAction SilentlyContinue
}
Read-Host 'Press Enter to close'
