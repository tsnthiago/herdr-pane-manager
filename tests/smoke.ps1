# tests/smoke.ps1 - teste de ponta a ponta do painel.ps1 dentro de um herdr em execucao.
#
#   pwsh ./tests/smoke.ps1                # testa o painel.ps1 do repositorio
#   pwsh ./tests/smoke.ps1 -Script <path> # testa outra copia (ex.: a instalada)
#
# Cria duas abas de rascunho (smoke-runner e smoke-alvo), roda o menu no runner apontando para o
# painel da aba alvo, aperta teclas via `herdr pane send-keys` e confere as posicoes reais dos
# paineis via `herdr pane layout`. Fecha as abas de rascunho no fim, mesmo se falhar.
# Efeito visivel: algumas acoes podem trocar a aba visivel por alguns segundos; no fim o teste
# volta para a aba que estava visivel antes.

param([string]$Script = (Join-Path $PSScriptRoot '..' 'painel.ps1'))

$ErrorActionPreference = 'Stop'
$Script = (Resolve-Path $Script).Path
$failures = 0

function J { param([Parameter(ValueFromRemainingArguments)][string[]]$a) (& herdr @a | Out-String | ConvertFrom-Json).result }
function Send-Keys([string[]]$k) { & herdr pane send-keys $script:RUN @k | Out-Null; Start-Sleep -Milliseconds 900 }
function Send-Line([string]$t) {
    if ($t) { & herdr pane send-text $script:RUN $t | Out-Null }
    & herdr pane send-keys $script:RUN enter | Out-Null; Start-Sleep -Milliseconds 1500
}
function Get-Rects { @((J pane layout --pane $script:ALVO).layout.panes) }
function Check([string]$name, [bool]$ok, [string]$detail) {
    if ($ok) { Write-Host "  ok   $name" -ForegroundColor Green }
    else { Write-Host "  FALHA $name :: $detail" -ForegroundColor Red; $script:failures++ }
}

$ws = (J workspace list).workspaces | Where-Object focused | Select-Object -First 1
$prevTab = (J tab list --workspace $ws.workspace_id).tabs | Where-Object focused | Select-Object -First 1
$runTab = J tab create --workspace $ws.workspace_id --label smoke-runner --no-focus
$alvoTab = J tab create --workspace $ws.workspace_id --label smoke-alvo --no-focus
$script:RUN = $runTab.root_pane.pane_id
$script:ALVO = $alvoTab.root_pane.pane_id
$created = @($runTab.tab.tab_id, $alvoTab.tab.tab_id)

try {
    & herdr pane run $RUN "pwsh -NoLogo -NoProfile -File `"$Script`" -PaneId $ALVO" | Out-Null
    Start-Sleep 4

    # 1. [d] painel novo a direita com 30%
    Send-Keys d; Send-Keys right; Send-Line '30'; Send-Line ''
    $r = Get-Rects
    $total = ($r | Measure-Object { $_.rect.width } -Sum).Sum
    $new = $r | Where-Object pane_id -ne $ALVO | Select-Object -First 1
    Check 'novo painel a direita (30%)' ($r.Count -eq 2 -and [math]::Abs($new.rect.width / $total - 0.3) -lt 0.03 -and $new.rect.x -gt 0) "rects: $($r | ConvertTo-Json -Compress -Depth 4)"

    # 2. [l] 4 paineis em grade 2x2 dividindo o painel alvo
    Send-Keys l; Send-Line '4'; Send-Keys a; Send-Keys 3; Send-Line ''; Send-Keys enter; Send-Line ''
    $r = Get-Rects
    Check 'criar 4 paineis em grade (total 5 na aba)' ($r.Count -eq 5) "paineis: $($r.Count)"

    # 3. [o] reorganizar a aba em colunas
    Send-Keys o; Send-Keys 1; Send-Keys enter
    Start-Sleep 2
    $r = Get-Rects
    $ys = @($r | ForEach-Object { $_.rect.y } | Sort-Object -Unique)
    Check 'reorganizar em 5 colunas' ($r.Count -eq 5 -and $ys.Count -eq 1 -and $ys[0] -eq 0) "rects: $($r | ConvertTo-Json -Compress -Depth 4)"
    $tmpTabs = @((J tab list --workspace $ws.workspace_id).tabs | Where-Object label -eq 'temp-reorganizar')
    Check 'sem abas temp-reorganizar sobrando' ($tmpTabs.Count -eq 0) "sobraram $($tmpTabs.Count)"

    Send-Keys q
    Start-Sleep 1
} finally {
    foreach ($t in (J tab list --workspace $ws.workspace_id).tabs) {
        if ($t.tab_id -in $created -or $t.label -eq 'temp-reorganizar') { & herdr tab close $t.tab_id | Out-Null }
    }
    if ($prevTab) { & herdr tab focus $prevTab.tab_id | Out-Null }
}

if ($failures) { Write-Host "$failures verificacao(oes) falharam." -ForegroundColor Red; exit 1 }
Write-Host 'Smoke test passou.' -ForegroundColor Green
