[CmdletBinding()]
    Param
    (
        [parameter(mandatory=$false, position=1, ValueFromRemainingArguments=$true)]$Remaining
    )
$ErrorActionPreference = "Stop"
$sha1 = (git describe --tags --dirty --always).Trim()
# Write-Output "Git: $sha1"
$now = Get-Date -Format "yyyy'-'MM'-'dd'T'HH':'mm':'sszzz"
$path = "github.com/scalesql/popmaint/pkg/build"
$flags = "-X '$path.builtFlag=$now' -X '$path.commitFlag=$sha1' -X '$path.versionFlag=0.1'"
Write-Output "Building..."
# Write-Output $flags
go build -ldflags "$($flags)" ./cmd/popmaint
if ($LastExitCode -ne 0) {
    exit
}
Write-Output "-------------------------------------------------------------------------------| <- 80 chars"
Write-Output "-----------------------------------------------------------------------------------------------------------------------| <- 120 chars"
# Write-Output "args: $($args)"
# Write-Output "Remaining: $($Remaining)"
$filtered = $Remaining | Where-Object -FilterScript {$_ -ne "-FIXED_CTRL_C"}
./popmaint.exe $filtered
Write-Output "PS: Exit: $($LastExitCode)"