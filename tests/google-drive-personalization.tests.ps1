#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Assert-True($Value, [string]$Message) { if (-not $Value) { throw $Message } }

$scriptPath = Join-Path $root 'scripts\80-personalization.ps1'
$source = Get-Content -LiteralPath $scriptPath -Raw
$tokens = $null
$parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors)
Assert-True ($parseErrors.Count -eq 0) "Sintaxe invalida: $($parseErrors.Message -join '; ')"
$resolverAst = $ast.Find({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Resolve-PcSetupGoogleDriveMountPointState' }, $true)
Invoke-Expression ('function Resolve-PcSetupGoogleDriveMountPointState ' + $resolverAst.Body.Extent.Text)

$expected = 'C:\Dados\Felipe\Drive'
$missingKey = Resolve-PcSetupGoogleDriveMountPointState -RegistryKeyExists $false -PropertyExists $false -ExpectedMountPoint $expected
$missingProperty = Resolve-PcSetupGoogleDriveMountPointState -RegistryKeyExists $true -PropertyExists $false -ExpectedMountPoint $expected
$valid = Resolve-PcSetupGoogleDriveMountPointState -RegistryKeyExists $true -PropertyExists $true -CurrentMountPoint "$expected\" -ExpectedMountPoint $expected
Assert-True ($missingKey.Status -eq 'PendingManual' -and $missingKey.Reason -eq 'RegistryKeyMissing') 'Chave ausente deve ser pendencia manual.'
Assert-True ($missingProperty.Status -eq 'PendingManual' -and $missingProperty.Reason -eq 'DefaultMountPointMissing') 'Propriedade ausente deve ser pendencia manual.'
Assert-True ($valid.Status -eq 'Ready' -and $valid.Action -eq 'AlreadyConfigured') 'Valor valido deve ser reconhecido sem escrita.'

foreach ($invalid in @('', 'Drive', "C:\invalido`nvalor", 'Z:\outro')) {
    $manual = Resolve-PcSetupGoogleDriveMountPointState -RegistryKeyExists $true -PropertyExists $true -CurrentMountPoint $invalid -ExpectedMountPoint $expected
    Assert-True ($manual.Status -eq 'ManualRequired') "Valor invalido ou incompativel deveria exigir ajuste manual: '$invalid'"
    $rejected = $false
    try { Resolve-PcSetupGoogleDriveMountPointState -RegistryKeyExists $true -PropertyExists $true -CurrentMountPoint $invalid -ExpectedMountPoint $expected -Required $true | Out-Null }
    catch { $rejected = $true }
    Assert-True $rejected "Integracao obrigatoria deveria falhar fechado: '$invalid'"
}
Assert-True ($source -match "PSObject\.Properties\['DefaultMountPoint'\]" -and $source -notmatch 'Get-ItemPropertyValue.+DefaultMountPoint') 'A propriedade opcional deve ser lida sem Get-ItemPropertyValue.'
Assert-True ($source -notmatch 'New-ItemProperty.+DefaultMountPoint') 'A reconciliacao nao deve criar ou sobrescrever DefaultMountPoint.'
$core = Get-Content -LiteralPath (Join-Path $root 'scripts\lib\PcSetup.Core.psm1') -Raw
Assert-True ($core -match 'GoogleDrive\[''Required''\] = \$false') 'Perfis existentes sem Required devem receber o padrao nao bloqueante.'

Write-Host 'PASS: estados do Google Drive distinguem pendencia, valor valido e configuracao invalida.' -ForegroundColor Green
