param(
    [string]$TargetFile = (Join-Path $PSScriptRoot '../scripts/Romain-Theo-Get-SystemInfoLogger.ps1')
)

$ErrorActionPreference = 'Stop'
$tokens = $parseErrors = $null
$scriptAst = [System.Management.Automation.Language.Parser]::ParseFile(
    (Resolve-Path -LiteralPath $TargetFile).Path, [ref]$tokens, [ref]$parseErrors
)
if ($parseErrors.Count) {
    throw ($parseErrors -join [Environment]::NewLine)
}

$writer = $scriptAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Write-Log'
}, $false)
if (-not $writer) {
    throw 'La fonction Write-Log est introuvable.'
}
. ([scriptblock]::Create($writer.Extent.Text))

$directory = Join-Path ([System.IO.Path]::GetTempPath()) "sysinfologger-$([guid]::NewGuid())[test]"
[void][System.IO.Directory]::CreateDirectory($directory)
try {
    $script:logFile = Join-Path $directory 'sysloginfo.log'
    Write-Log 'Collecte 1 : mémoire'
    Write-Log 'Collecte 2 : réseau'
    $lines = @(Get-Content -LiteralPath $script:logFile -Encoding UTF8)
    if ($lines.Count -ne 2 -or $lines[0] -cne 'Collecte 1 : mémoire' -or $lines[1] -cne 'Collecte 2 : réseau') {
        throw 'Chaque entrée doit être ajoutée au journal en UTF-8.'
    }

    $script:logFile = Join-Path $directory 'absent/sysloginfo.log'
    $writeFailed = $false
    $ErrorActionPreference = 'Continue'
    try {
        Write-Log 'Entrée impossible à écrire'
    }
    catch {
        $writeFailed = $true
    }
    finally {
        $ErrorActionPreference = 'Stop'
    }
    if (-not $writeFailed) {
        throw 'Un emplacement indisponible doit produire une erreur bloquante.'
    }
}
finally {
    Remove-Item -LiteralPath $directory -Recurse -Force
}

Write-Output 'PASS : écriture et erreurs du journal'
