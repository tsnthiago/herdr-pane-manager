# install.ps1 - instala (ou remove) o herdr-pane-manager no herdr do usuario.
#
#   pwsh ./install.ps1                      # instala com o atalho prefix+m
#   pwsh ./install.ps1 -Key 'prefix+alt+m'  # outro atalho
#   pwsh ./install.ps1 -Uninstall           # remove o atalho e o script
#
# O que faz:
#   1. confere herdr (>= 0.7.0) e PowerShell 7;
#   2. copia painel.ps1 para <pasta do config.toml>/scripts/painel.ps1;
#   3. faz backup do config.toml e grava um bloco [[keys.command]] entre marcadores
#      (reinstalar substitui o bloco, nunca duplica);
#   4. valida com `herdr config check` (restaura o backup se falhar) e recarrega o servidor.

[CmdletBinding()]
param(
    [string]$Key = 'prefix+m',
    [string]$Width = '70%',
    [string]$Height = '90%',
    [switch]$Uninstall,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$Begin = '# >>> herdr-pane-manager >>>'
$End = '# <<< herdr-pane-manager <<<'
$MinVersion = [version]'0.7.0'

function Write-Step([string]$m) { Write-Host "==> $m" -ForegroundColor Cyan }
function Fail([string]$m) { Write-Host "ERRO: $m" -ForegroundColor Red; exit 1 }

# --- pre-requisitos ---
if ($PSVersionTable.PSVersion.Major -lt 7) { Fail "rode com PowerShell 7 (pwsh). Versao atual: $($PSVersionTable.PSVersion)" }
$herdr = Get-Command herdr -ErrorAction SilentlyContinue
if (-not $herdr) { Fail 'herdr nao esta no PATH. Instale em https://herdr.dev e rode de novo.' }
$verText = (& herdr --version 2>&1 | Out-String).Trim()
if ($verText -match '(\d+\.\d+\.\d+)') {
    if ([version]$Matches[1] -lt $MinVersion) { Fail "herdr $($Matches[1]) e antigo; precisa de $MinVersion ou mais (herdr update)." }
} else { Write-Warning "nao consegui ler a versao do herdr ('$verText'); seguindo." }

# --- caminhos ---
$isWin = $IsWindows -or $env:OS -eq 'Windows_NT'
$configPath = if ($env:HERDR_CONFIG_PATH) { $env:HERDR_CONFIG_PATH }
    elseif ($isWin) { Join-Path $env:APPDATA 'herdr\config.toml' }
    else { Join-Path $HOME '.config/herdr/config.toml' }
$configDir = Split-Path $configPath -Parent
$scriptDir = Join-Path $configDir 'scripts'
$target = Join-Path $scriptDir 'painel.ps1'
$source = Join-Path $PSScriptRoot 'painel.ps1'

$text = if (Test-Path $configPath) { Get-Content $configPath -Raw } else { '' }
if ($null -eq $text) { $text = '' }

# Remove o nosso bloco marcado e tambem blocos antigos sem marcador que chamam painel.ps1
function Remove-OurBlock([string]$t) {
    $t = [regex]::Replace($t, "(?s)\r?\n?$([regex]::Escape($Begin)).*?$([regex]::Escape($End))[^\n]*\n?", "`n")
    $t = [regex]::Replace($t, '(?ms)^\[\[keys\.command\]\][^\[]*?painel\.ps1[^\[]*?(?=^\[|\z)', '')
    return $t.TrimEnd() + "`n"
}

function Save-Config([string]$newText) {
    New-Item -ItemType Directory -Force $configDir | Out-Null
    $backup = $null
    if (Test-Path $configPath) {
        $backup = "$configPath.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Copy-Item $configPath $backup
        Write-Step "backup do config: $backup"
    }
    Set-Content -Path $configPath -Value $newText -NoNewline -Encoding utf8NoBOM
    $check = (& herdr config check 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $check -notmatch 'ok') {
        if ($backup) { Copy-Item $backup $configPath -Force } else { Remove-Item $configPath }
        Fail "herdr config check recusou a configuracao; o config.toml original foi restaurado.`n$check"
    }
    Write-Step "herdr config check: $check"
    $reload = (& herdr server reload-config 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -eq 0) { Write-Step 'servidor do herdr recarregado' }
    else { Write-Warning "nao recarreguei o servidor (talvez nao esteja rodando). Abra o herdr ou rode 'herdr server reload-config'. Saida: $reload" }
}

# --- desinstalar ---
if ($Uninstall) {
    $newText = Remove-OurBlock $text
    if ($newText.Trim() -ne $text.Trim()) { Save-Config $newText; Write-Step 'atalho removido do config.toml' }
    else { Write-Step 'nenhum atalho do herdr-pane-manager no config.toml' }
    if (Test-Path $target) { Remove-Item $target; Write-Step "removido $target" }
    Write-Host 'Desinstalado.' -ForegroundColor Green
    exit 0
}

# --- instalar ---
if (-not (Test-Path $source)) { Fail "nao achei $source; rode o install.ps1 de dentro da pasta do repositorio." }

# Conflito de atalho: com atalhos padrao do herdr ou com outros do usuario (fora do nosso bloco)
$cleanText = Remove-OurBlock $text
$quoted = '"' + $Key + '"'
$defaults = (& herdr --default-config 2>&1 | Out-String)
$clash = @()
foreach ($line in ($defaults -split "`n")) { if ($line -match "^\s*#?\s*([a-z_]+)\s*=\s*$([regex]::Escape($quoted))") { $clash += "padrao do herdr: $($Matches[1])" } }
foreach ($line in ($cleanText -split "`n")) { if ($line -match "^\s*([a-z_]+)\s*=\s*$([regex]::Escape($quoted))") { $clash += "seu config.toml: $($Matches[1]) = $quoted" } }
if ($clash -and -not $Force) {
    Fail "o atalho $Key ja e usado ($($clash -join '; ')). Escolha outro com -Key ou use -Force."
}

New-Item -ItemType Directory -Force $scriptDir | Out-Null
Copy-Item $source $target -Force
Write-Step "script copiado para $target"

$exe = if ($isWin) { 'pwsh.exe' } else { 'pwsh' }
if ($target.Contains("'")) { Fail "o caminho $target tem aspas simples; nao da para gravar no TOML." }
$block = @"
$Begin
[[keys.command]]
key = "$Key"
type = "popup"
command = '$exe -NoLogo -NoProfile -File "$target"'
description = "gerenciar paineis e abas (criar, layouts, mover, redimensionar)"
width = "$Width"
height = "$Height"
$End
"@
$newText = ($cleanText.TrimEnd() + "`n`n" + $block + "`n").TrimStart()
Save-Config $newText

Write-Host ''
Write-Host "Instalado. No herdr, aperte $Key (prefix padrao: ctrl+b) para abrir o gerenciador." -ForegroundColor Green
