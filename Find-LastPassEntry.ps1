#Requires -Version 5.1
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$SearchTerm,

    [string]$BackupDir = "$env:USERPROFILE\Documents\Backups",
    [string]$ArchivePath = "",
    [string]$SevenZipPath = "C:\Program Files\7-Zip\7z.exe",
    [switch]$CopyPassword
)

function Exit-WithPause {
    param([int]$Code = 0)
    Write-Host ""
    Read-Host "Press Enter to exit and clear screen" | Out-Null
    Clear-Host
    exit $Code
}

# 1. Verify 7-Zip exists
if (-not (Test-Path $SevenZipPath)) {
    Write-Error "7-Zip not found at '$SevenZipPath'. Install 7-Zip or pass -SevenZipPath."
    Exit-WithPause 1
}

# 2. Locate the newest backup archive if a specific file wasn't provided
if ([string]::IsNullOrWhiteSpace($ArchivePath)) {
    $latestArchive = Get-ChildItem -Path $BackupDir -Filter "LastPass_Backup_*.7z" -ErrorAction SilentlyContinue |
                     Sort-Object LastWriteTime -Descending |
                     Select-Object -First 1

    if (-not $latestArchive) {
        Write-Error "No 'LastPass_Backup_*.7z' files found in '$BackupDir'."
        Exit-WithPause 1
    }
    $ArchivePath = $latestArchive.FullName
} elseif (-not (Test-Path $ArchivePath)) {
    Write-Error "Specified archive not found: '$ArchivePath'"
    Exit-WithPause 1
}

Write-Host "Using backup: $ArchivePath" -ForegroundColor Cyan

# 3. Prompt securely for the archive password
$secPass = Read-Host -Prompt "Enter backup password" -AsSecureString
$bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secPass)

$csvLines = @()
$exitCode = 0

try {
    $plainPass = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    if ([string]::IsNullOrWhiteSpace($plainPass)) {
        Write-Error "Password cannot be empty."
        Exit-WithPause 1
    }

    # Decrypt to stdout in memory (-so), suppressing 7-Zip banner/progress noise (-bso0 -bsp0)
    $csvLines = & $SevenZipPath e -so -bso0 -bsp0 "-p$plainPass" "$ArchivePath" 2>$null
    $exitCode = $LASTEXITCODE
}
finally {
    # Immediately zero out the plain-text password in memory
    if ($bstr -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    $plainPass = $null
    [System.GC]::Collect()
}

if ($exitCode -ne 0 -or $csvLines.Count -eq 0) {
    Write-Error "Failed to decrypt archive (wrong password or corrupted file)."
    Exit-WithPause 1
}

# 4. Parse CSV in memory and filter for the search term
$entries = $csvLines | ConvertFrom-Csv
$matches = $entries | Where-Object {
    $_.name -like "*$SearchTerm*" -or
    $_.url -like "*$SearchTerm*" -or
    $_.username -like "*$SearchTerm*"
}

if (-not $matches) {
    Write-Host "No entries matched '$SearchTerm'." -ForegroundColor Yellow
} else {
    # 5. Display matching entries cleanly
    $matches | Format-List name, url, username, password, grouping, extra

    # Optional: Copy password to clipboard if -CopyPassword was passed and 1 match was found
    if ($CopyPassword) {
        $matchArray = @($matches)
        if ($matchArray.Count -eq 1) {
            Set-Clipboard -Value $matchArray[0].password
            Write-Host "Password for '$($matchArray[0].name)' copied to clipboard." -ForegroundColor Green
        } else {
            Write-Host "Multiple matches found ($($matchArray.Count)); refine your search term to use -CopyPassword." -ForegroundColor Yellow
        }
    }
}

# Clear sensitive arrays before pausing
$csvLines = $null
$entries = $null
$matches = $null

Exit-WithPause 0
