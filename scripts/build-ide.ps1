param(
    [string]$Version = "0.1.5",
    [string]$OutputDir = "dist",
    [switch]$SkipSdkBuild
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ideRoot = Split-Path -Parent $scriptDir
$workspaceRoot = Split-Path -Parent $ideRoot
$toolchainRoot = if ([string]::IsNullOrWhiteSpace($env:PORDOSOL_TOOLCHAIN_ROOT)) {
    $workspaceRoot
} else {
    $env:PORDOSOL_TOOLCHAIN_ROOT
}

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host " Por do Sol Studio - Build da IDE Oficial v$Version" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan

# 1. Sincronizar SDK e Binarios Nativos
Write-Host "`n[1/4] Preparando Toolchain e SDK Embutidos..." -ForegroundColor Yellow
$binDir = Join-Path $ideRoot "resources\bin"
$stdlibDir = Join-Path $ideRoot "resources\stdlib"

New-Item -ItemType Directory -Force -Path $binDir | Out-Null
New-Item -ItemType Directory -Force -Path $stdlibDir | Out-Null

$compiladorExe = Join-Path $toolchainRoot "compilador-portugues\target\release\compilador.exe"
$interpretadorExe = Join-Path $toolchainRoot "compilador-portugues\target\release\interpretador.exe"
$pordosolExe = Join-Path $toolchainRoot "ferramentas-cli\target\release\pordosol.exe"
$stdlibProject = Join-Path $toolchainRoot "sistema-padrao"
$stdlibCandidates = @(
    (Join-Path $toolchainRoot "ferramentas-cli\dist\sistema.pbl"),
    (Join-Path $stdlibProject "dist\sistema.pbl"),
    (Join-Path $ideRoot "resources\bin\stdlib\dist\sistema.pbl")
)

if (-not (Test-Path -LiteralPath $compiladorExe) -and -not $SkipSdkBuild) {
    Write-Host "Compilando compilador e interpretador em release..." -ForegroundColor Gray
    Push-Location (Join-Path $toolchainRoot "compilador-portugues")
    & cargo build --release --bin compilador --bin interpretador
    if ($LASTEXITCODE -ne 0) { throw "Falha ao compilar compilador e interpretador." }
    Pop-Location
}

if (-not (Test-Path -LiteralPath $pordosolExe) -and -not $SkipSdkBuild) {
    Write-Host "Compilando ferramenta CLI em release..." -ForegroundColor Gray
    Push-Location (Join-Path $toolchainRoot "ferramentas-cli")
    & cargo build --release
    if ($LASTEXITCODE -ne 0) { throw "Falha ao compilar a ferramenta CLI." }
    Pop-Location
}

$toolchainFiles = @(
    @{ Source = $compiladorExe; Destination = (Join-Path $binDir "compilador.exe") },
    @{ Source = $interpretadorExe; Destination = (Join-Path $binDir "interpretador.exe") },
    @{ Source = $pordosolExe; Destination = (Join-Path $binDir "pordosol.exe") }
)

foreach ($tool in $toolchainFiles) {
    if (Test-Path -LiteralPath $tool.Source) {
        Copy-Item -LiteralPath $tool.Source -Destination $tool.Destination -Force
    } elseif (Test-Path -LiteralPath $tool.Destination) {
        Write-Host "Mantendo binario ja integrado: $($tool.Destination)" -ForegroundColor Gray
    } else {
        throw "Binario obrigatorio nao encontrado: '$($tool.Source)' nem '$($tool.Destination)'"
    }
}

$stdlibPbl = $stdlibCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $stdlibPbl -and (Test-Path -LiteralPath $stdlibProject)) {
    Write-Host "Compilando biblioteca padrao..." -ForegroundColor Gray
    Push-Location $stdlibProject
    & (Join-Path $binDir "compilador.exe") --compilar-biblioteca=.
    $stdlibBuildExitCode = $LASTEXITCODE
    Pop-Location
    if ($stdlibBuildExitCode -ne 0) { throw "Falha ao compilar a biblioteca padrao." }
    $stdlibPbl = $stdlibCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}

if ($stdlibPbl) {
    Copy-Item -LiteralPath $stdlibPbl -Destination (Join-Path $stdlibDir "sistema.pbl") -Force
} elseif (-not (Test-Path -LiteralPath (Join-Path $stdlibDir "sistema.pbl"))) {
    throw "Biblioteca padrao nao encontrada. Procurei: $($stdlibCandidates -join ', ')"
}

Write-Host "OK: Binarios compilador, interpretador e pordosol integrados em resources/bin!" -ForegroundColor Green

# 2. Compilar a Extensao Nativa Por do Sol
Write-Host "`n[2/4] Preparando a Extensao Nativa Por do Sol..." -ForegroundColor Yellow
$extDir = Join-Path $ideRoot "extensions\pordosol"
if (Test-Path -LiteralPath $extDir) {
    Write-Host "OK: Extensao pordosol configurada em extensions/pordosol!" -ForegroundColor Green
}

# 3. Validar Product Branding e Gerar Ícones
Write-Host "`n[3/4] Sincronizando ícones, banners e product.json..." -ForegroundColor Yellow
if (Test-Path -LiteralPath (Join-Path $scriptDir "generate-icons.ps1")) {
    & (Join-Path $scriptDir "generate-icons.ps1")
}
$productJson = Get-Content -Raw -LiteralPath (Join-Path $ideRoot "product.json") | ConvertFrom-Json
Write-Host "Nome: $($productJson.nameLong)" -ForegroundColor White
Write-Host "App Name: $($productJson.applicationName)" -ForegroundColor White
Write-Host "OK: Branding oficial validado com sucesso!" -ForegroundColor Green

# 4. Resumo da IDE Oficial
Write-Host "`n[4/4] Estrutura da IDE Oficial pronta para empacotamento!" -ForegroundColor Yellow
Write-Host "Diretorio base: $ideRoot" -ForegroundColor White
Write-Host "Extensoes embutidas: extensions/pordosol" -ForegroundColor White
Write-Host "SDK nativo: resources/bin (compilador.exe, interpretador.exe, pordosol.exe)" -ForegroundColor White
Write-Host "Biblioteca Padrao: resources/stdlib (sistema.pbl)" -ForegroundColor White

Write-Host "`n==============================================" -ForegroundColor Cyan
Write-Host " IDE Por do Sol Studio v$Version pronta!" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
