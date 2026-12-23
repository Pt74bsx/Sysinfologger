param(
    [string]$TargetFile = (Join-Path $PSScriptRoot '../scripts/Romain-Theo-Get-SystemInfoLogger.ps1')
)
$ErrorActionPreference = 'Stop'

$tokens = $parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
    (Resolve-Path -LiteralPath $TargetFile).Path, [ref]$tokens, [ref]$parseErrors
)
if ($parseErrors.Count) { throw ($parseErrors -join [Environment]::NewLine) }
$collector = $ast.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Get-MachineInfo'
}, $false)
if (-not $collector) { throw 'Get-MachineInfo not found.' }
. ([scriptblock]::Create($collector.Extent.Text))

function Assert-Equal($Actual, $Expected, $Label) {
    if ($Actual -cne $Expected) { throw "${Label}: expected [$Expected], got [$Actual]" }
}

function Get-CimInstance($ClassName, $CimSession) {
    $script:cimCalls.Add("$ClassName|${CimSession}")
    if ($ClassName -eq 'CIM_OperatingSystem') {
        [pscustomobject]@{
            TotalVisibleMemorySize = 8MB
            FreePhysicalMemory = 2MB
            MUILanguages = $script:fakeLanguages
        }
    }
}

function Get-NetIPConfiguration {
    $script:localNetworkCalls++
    [pscustomobject]@{ IPv4Address = [pscustomobject]@{ IPAddress = '192.0.2.10' } }
    [pscustomobject]@{ IPv4Address = $null }
}

function Invoke-Command($Session, [scriptblock]$ScriptBlock) {
    Assert-Equal $Session 'test-ps-session' 'Remote PS session'
    if ($ScriptBlock.ToString().Contains('COMPUTERNAME')) {
        $script:remoteHostCalls++
        'REMOTE-TEST'
    } else {
        $script:remoteNetworkCalls++
        [pscustomobject]@{ IPv4Address = [pscustomobject]@{ IPAddress = '192.0.2.20' } }
    }
}

$script:session = 'test-ps-session'
$script:cimSession = 'test-cim-session'
$savedComputerName = $env:COMPUTERNAME
$env:COMPUTERNAME = 'LOCAL-TEST'
try {
    foreach ($remote in $false, $true) {
        $script:cimCalls = [System.Collections.Generic.List[string]]::new()
        $script:localNetworkCalls = $script:remoteHostCalls = $script:remoteNetworkCalls = 0
        $script:fakeLanguages = if ($remote) { @('fr-CH', 'en-US') } else { @('fr-CH') }
        $cimTarget = if ($remote) { $script:cimSession } else { '' }
        if ($remote) {
            Get-MachineInfo -IPAddress ([ipaddress]'192.0.2.20')
        } else {
            Get-MachineInfo
        }

        Assert-Equal (@($script:cimCalls | Where-Object { $_ -eq "CIM_OperatingSystem|$cimTarget" }).Count) 1 "OS query count (remote=$remote)"
        Assert-Equal $script:cimCalls.Count 5 'Total CIM calls'
        Assert-Equal ($script:language -join ',') ($script:fakeLanguages -join ',') 'Language output'
        Assert-Equal $script:totalRAM 8 'Total RAM'
        Assert-Equal $script:freeRAM 2 'Free RAM'
        Assert-Equal $script:usedRAM 6 'Used RAM'
        Assert-Equal @($script:ipLocal).Count 1 'IPv4 interfaces'
        if ($remote) {
            Assert-Equal $script:hostname 'REMOTE-TEST' 'Hostname'
            Assert-Equal $script:ipLocal.IPv4Address.IPAddress '192.0.2.20' 'IPv4'
            Assert-Equal $script:remoteHostCalls 1 'Remote hostname calls'
            Assert-Equal $script:remoteNetworkCalls 1 'Remote network calls'
            Assert-Equal $script:localNetworkCalls 0 'Local network calls'
        } else {
            Assert-Equal $script:hostname 'LOCAL-TEST' 'Hostname'
            Assert-Equal $script:ipLocal.IPv4Address.IPAddress '192.0.2.10' 'IPv4'
            Assert-Equal $script:localNetworkCalls 1 'Local network calls'
            Assert-Equal ($script:remoteHostCalls + $script:remoteNetworkCalls) 0 'Remote calls'
        }
        Write-Output "PASS: simulated collection (remote=$remote)"
    }
}
finally {
    $env:COMPUTERNAME = $savedComputerName
}
