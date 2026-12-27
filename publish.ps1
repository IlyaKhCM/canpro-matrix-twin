# Publishes this repository to the gh account that is logged in right now.
#
#   powershell -ExecutionPolicy Bypass -File publish.ps1 -Owner <account-or-org>
#   powershell -ExecutionPolicy Bypass -File publish.ps1 -Owner <org> -Name canpro-tools -Public
#
# The history and file bytes are the same ones pushed earlier, only the
# destination changes, so switching gh accounts later is one command.
param(
    [Parameter(Mandatory = $true)][string]$Owner,
    [string]$Name = "canpro-matrix-twin",
    [switch]$Public
)

$ErrorActionPreference = "Stop"

$status = gh auth status 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { throw "gh is not logged in. Run 'gh auth login' first." }
$account = [regex]::Match($status, 'Logged in to github\.com account (\S+)').Groups[1].Value
Write-Host "gh account: $account"
Write-Host "target    : $Owner/$Name ($(if ($Public) { 'public' } else { 'private' }))"

$exists = gh repo view "$Owner/$Name" --json name 2>$null
if ($LASTEXITCODE -ne 0) {
    $visibility = if ($Public) { "--public" } else { "--private" }
    gh repo create "$Owner/$Name" $visibility `
        --description "CANpro V1.50 installer, ZLG driver and the MatrixPanel twin shim (real CANAnalyst-II or virtual bus over socketcand/SLCAN)"
    if ($LASTEXITCODE -ne 0) { throw "gh repo create failed" }
    Write-Host "created $Owner/$Name"
} else {
    Write-Host "repository exists, pushing the local history into it"
}

$url = "https://github.com/$Owner/$Name.git"
git remote set-url origin $url 2>$null
if ($LASTEXITCODE -ne 0) { git remote add origin $url }
git push -u origin main
if ($LASTEXITCODE -ne 0) { throw "git push failed" }

Write-Host ""
Write-Host "published: https://github.com/$Owner/$Name"
