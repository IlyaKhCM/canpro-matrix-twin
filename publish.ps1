# Publishes this repository to the gh account that is logged in right now.
#
#   powershell -ExecutionPolicy Bypass -File publish.ps1 -Owner <account-or-org>
#   powershell -ExecutionPolicy Bypass -File publish.ps1 -Owner <org> -Name canpro-tools -Public
#
# The history, tags and file bytes are the same ones pushed earlier, only the
# destination changes, so switching gh accounts later is one command.
param(
    [Parameter(Mandatory = $true)][string]$Owner,
    [string]$Name = "canpro-matrix-twin",
    [switch]$Public
)

$ErrorActionPreference = "Stop"

$status = gh auth status 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) {
    throw "gh is not logged in. Run 'gh auth login' first."
}
$account = ($status -split "`n" | Select-String -Pattern 'Active account: true' -Context 0,0)
$name = ($status -split "`n" | Select-String -Pattern 'Logged in to github.com account (\S+)').Matches.Groups[1].Value
Write-Host "gh account: $name"
Write-Host "target    : $Owner/$Name  ($(if ($Public) { 'public' } else { 'private' }))"

$exists = gh repo view "$Owner/$Name" --json name 2>$null
if ($LASTEXITCODE -eq 0) {
    throw "$Owner/$Name already exists. Pick another -Name or delete it first."
}

$visibility = if ($Public) { "--public" } else { "--private" }
gh repo create "$Owner/$Name" $visibility --source . --push `
    --description "CANpro V1.50 installer, ZLG driver and the MatrixPanel twin shim (real CANAnalyst-II or virtual bus over socketcand/SLCAN)"
if ($LASTEXITCODE -ne 0) { throw "gh repo create failed" }

git remote set-url origin "https://github.com/$Owner/$Name.git"
git remote -v
Write-Host ""
Write-Host "published: https://github.com/$Owner/$Name"
