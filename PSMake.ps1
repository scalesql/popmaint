Param (
    [string]$version = "dev",
    [switch]$Sign = $false
)
$ErrorActionPreference = "Stop"

function Test-AzureLogin {
    try {
        az account show --output none 2>$null
        return $true
    }
    catch {
        return $false
    }
}

Write-Output "Running PSBuild.ps1..."
$target=".\deploy\popmaint"
Write-Output "Target: $target"

# $now = Get-Date -UFormat "%Y-%m-%d_%T"
$sha1 = (git describe --tags --dirty --always).Trim()
$gitBranch = (git rev-parse --abbrev-ref HEAD)
if ($gitBranch -ne "master") {
    $sha1 = $sha1 + "-$($gitBranch)"
}
$semver = ConvertTo-Semver -Version $version
Write-Host "" 
Write-Host "Version:    $version ($($semver.ToString()))"  -ForegroundColor Green
Write-Host "Git:        $sha1"                             -ForegroundColor Green
$now = Get-Date -Format "yyyy'-'MM'-'dd'T'HH':'mm':'sszzz"
Write-Host "Build Date: $now"
Write-Host "" 

$stdZip = ".\deploy\popmaint.$($version).zip"
If (Test-Path -Path $stdZip) {
    Write-Error "Error: $($stdZip) exists"
    Exit
}

if ($Sign -and -not (Test-AzureLogin)) {
    try {
        az login `
            --use-device-code `
            --scope "https://codesigning.azure.net/.default" | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure login failed."
        }
    }
    catch {
        Write-Error $_
        exit 1
    }
    Write-Host "Azure login successful"
}

Write-Output "Running go test..."
$env:POPMAINT_DBSERVER = "D40,53796"
# hottest test ./...
go test -count=1 ./...
if ($LastExitCode -ne 0) {
    exit
}

Write-Output "Building popmaint.exe..."
# go build -o "$($target)\xelogstash.exe" -a -ldflags "-X main.sha1ver=$sha1 -X main.buildTime=$now" ".\cmd\xelogstash"
$path = "github.com/scalesql/popmaint/internal/build"
$flags = "-X '$path.builtFlag=$now' -X '$path.commitFlag=$sha1' -X '$path.versionFlag=$($semver.ToString())'"
go build -trimpath -a -o "$($target)\popmaint.exe" -ldflags "$($flags)" ./cmd/popmaint
if ($LastExitCode -ne 0) {
    exit
}



if ($Sign) {
    # Signing code
    Write-Host "Signing POPMAINT.EXE..."
    sign.exe code artifact-signing `
        -b "C:\dev\github.com\scalesql\popmaint\deploy\popmaint" `
        --artifact-signing-endpoint "https://cus.codesigning.azure.net/" `
        --artifact-signing-certificate-profile "sign-cert" `
        --artifact-signing-account "acct-codesign" `
        popmaint.exe `
        -v Warning `
        --azure-credential-type azure-cli

    $signature = Get-AuthenticodeSignature "$($target)\popmaint.exe"

    if ($signature.Status -ne 'Valid') {
        Write-Error "Signature validation failed: $($signature.Status)"
        exit 1
    }

    Write-Host "Signed by: $($signature.SignerCertificate.Subject)"
    Write-Host "Issuer:    $($signature.SignerCertificate.Issuer)"
    Write-Host "Expires :  $($signature.SignerCertificate.NotAfter)"
}

Write-Output "TODO: Copying Files..."
go-licenses report  ./... --ignore github.com/scalesql --template docs/notice.tmpl > deploy/popmaint/NOTICE.md
# TODO Copy-Item -Path ".\static\docs\LICENSE-EXE.html"   -Destination "$target\LICENSE.html"
# This is my blackfriday at https://github.com/billgraziano/blackfriday
# My blackfriday embeds the CSS in the HTML
blackfriday-tool -css .\docs\style.css -embed .\docs\DOCS.md    ".\deploy\popmaint\DOCS.html"
blackfriday-tool -css .\docs\style.css -embed .\README.md       ".\deploy\popmaint\README.html"

Write-Host "Writing Zip Files..."
# Standard Zip file
$stdCompress = @{
    Path = $target
    CompressionLevel = "Fastest"
    DestinationPath = $stdZip
    Update = $true
}
Compress-Archive @stdCompress
Write-Output "Done."
