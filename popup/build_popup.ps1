param(
    [string]$Sdk = "D:\Dev\Android\Sdk",
    [string]$Api = "36"
)
$ErrorActionPreference = "Stop"
$bt = Join-Path $Sdk "build-tools\36.0.0"
$jar = Join-Path $Sdk "platforms\android-$Api\android.jar"
Set-Location $PSScriptRoot
Remove-Item classes, dex, unaligned.apk, aligned.apk, popup.apk -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory classes, dex | Out-Null
$srcs = Get-ChildItem src -Recurse -Filter *.java | ForEach-Object FullName
& javac -source 1.8 -target 1.8 -classpath $jar -d classes $srcs
$classes = Get-ChildItem classes -Recurse -Filter *.class | ForEach-Object FullName
& "$bt\d8.bat" --lib $jar --min-api 29 --output dex $classes
& "$bt\aapt2.exe" link -o unaligned.apk -I $jar --manifest AndroidManifest.xml -A assets
python -c "import zipfile; z=zipfile.ZipFile('unaligned.apk','a'); z.write('dex/classes.dex','classes.dex'); z.close()"
& "$bt\zipalign.exe" -f 4 unaligned.apk aligned.apk
if (-not (Test-Path debug.keystore)) {
    & keytool -genkeypair -keystore debug.keystore -storepass android -keypass android `
        -alias androiddebugkey -dname "CN=Android Debug,O=Android,C=US" `
        -keyalg RSA -keysize 2048 -validity 10000
}
& "$bt\apksigner.bat" sign --ks debug.keystore --ks-pass pass:android --key-pass pass:android --out popup.apk aligned.apk
& "$bt\apksigner.bat" verify popup.apk
Write-Host "built: $PSScriptRoot\popup.apk"
