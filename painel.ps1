# painel.ps1 - herdr-pane-manager: gerenciador de paineis e abas do herdr, aberto num popup.
# https://github.com/tsnthiago/herdr-pane-manager
# Instale com install.ps1, que copia este arquivo para <pasta do config.toml>/scripts/ e cria o atalho
# (padrao: prefix+m) como [[keys.command]] type = "popup".
# O painel alvo inicial e o painel ativo do herdr (HERDR_ACTIVE_PANE_ID). Use [s] para escolher outro.
# Requer herdr >= 0.7.0 (pane move) e PowerShell 7 (pwsh).

param([string]$PaneId = $env:HERDR_ACTIVE_PANE_ID)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$script:H = if ($env:HERDR_BIN_PATH) { $env:HERDR_BIN_PATH } else { 'herdr' }
$script:Msg = ''
$e = [char]27
$C = @{ dim = "$e[2m"; b = "$e[1m"; cy = "$e[36m"; ye = "$e[33m"; gr = "$e[32m"; rd = "$e[31m"; mg = "$e[35m"; r = "$e[0m" }

function Invoke-Herdr {
    param([Parameter(ValueFromRemainingArguments)][string[]]$A)
    $out = & $script:H @A 2>&1 | Out-String
    $j = $null
    try { $j = $out | ConvertFrom-Json } catch { }
    if ($j -and $j.error) { throw $j.error.message }
    if ($LASTEXITCODE -ne 0) { throw $out.Trim() }
    if ($j) { return $j.result }
}

function Get-PaneName($p) {
    if ($p.label) { return $p.label }
    if ($p.agent) { return $p.agent }
    if ($p.terminal_title_stripped) {
        $t = Split-Path $p.terminal_title_stripped -Leaf
        if ($t.Length -gt 18) { $t = $t.Substring(0, 18) }
        return $t
    }
    return 'shell'
}

function Get-State {
    if (-not $PaneId) {
        $ftab = (Invoke-Herdr tab list).tabs | Where-Object focused | Select-Object -First 1
        $cur = (Invoke-Herdr pane list).panes | Where-Object { $_.focused -and $_.tab_id -eq $ftab.tab_id } | Select-Object -First 1
        $script:PaneId = $cur.pane_id
    }
    $pane = (Invoke-Herdr pane get $script:PaneId).pane
    $ws = $pane.workspace_id
    $tabs = @((Invoke-Herdr tab list --workspace $ws).tabs)
    $panes = @((Invoke-Herdr pane list --workspace $ws).panes)
    $layout = (Invoke-Herdr pane layout --pane $script:PaneId).layout
    [pscustomobject]@{ Pane = $pane; Ws = $ws; Tabs = $tabs; Panes = $panes; Layout = $layout }
}

# Mapa ASCII da aba do painel alvo, em escala
function Show-Map($layout, $panes, $names = $null) {
    $W = 56; $Hh = 12
    $aw = [double]$layout.area.width; $ah = [double]$layout.area.height
    $grid = New-Object 'char[,]' $Hh, $W
    for ($y = 0; $y -lt $Hh; $y++) { for ($x = 0; $x -lt $W; $x++) { $grid[$y, $x] = ' ' } }
    $labels = @()
    foreach ($r in $layout.panes) {
        $x0 = [int][math]::Round(($r.rect.x - $layout.area.x) * $W / $aw)
        $x1 = [int][math]::Round(($r.rect.x - $layout.area.x + $r.rect.width) * $W / $aw) - 1
        $y0 = [int][math]::Round(($r.rect.y - $layout.area.y) * $Hh / $ah)
        $y1 = [int][math]::Round(($r.rect.y - $layout.area.y + $r.rect.height) * $Hh / $ah) - 1
        $x1 = [math]::Max($x1, $x0 + 2); $y1 = [math]::Max($y1, $y0 + 2)
        $x1 = [math]::Min($x1, $W - 1); $y1 = [math]::Min($y1, $Hh - 1)
        $sel = $r.pane_id -eq $script:PaneId
        $hc = if ($sel) { '=' } else { '-' }; $vc = if ($sel) { '#' } else { '|' }
        for ($x = $x0; $x -le $x1; $x++) { $grid[$y0, $x] = $hc; $grid[$y1, $x] = $hc }
        for ($y = $y0; $y -le $y1; $y++) { $grid[$y, $x0] = $vc; $grid[$y, $x1] = $vc }
        if ($names) { $name = $names[$r.pane_id] }
        else {
            $p = $panes | Where-Object pane_id -eq $r.pane_id
            $name = "$(($r.pane_id -split ':')[-1]) $(Get-PaneName $p)"
        }
        $room = $x1 - $x0 - 1
        if ($name.Length -gt $room) { $name = $name.Substring(0, [math]::Max($room, 0)) }
        $cy = [int](($y0 + $y1) / 2); $cx = $x0 + 1 + [int](($room - $name.Length) / 2)
        for ($i = 0; $i -lt $name.Length; $i++) { $grid[$cy, ($cx + $i)] = $name[$i] }
    }
    for ($y = 0; $y -lt $Hh; $y++) {
        $line = -join (0..($W - 1) | ForEach-Object { $grid[$y, $_] })
        $line = $line -replace '([=#]+)', "$($C.ye)`$1$($C.r)"
        Write-Host "   $line"
    }
}

function Show-Screen($s) {
    Write-Host "$e[2J$e[H" -NoNewline
    $tab = $s.Tabs | Where-Object tab_id -eq $s.Pane.tab_id
    Write-Host " $($C.b)$($C.cy)herdr · paineis e abas$($C.r)"
    Write-Host " Painel alvo: $($C.b)$($s.Pane.pane_id) $(Get-PaneName $s.Pane)$($C.r)  na aba $($C.b)$($tab.number) $($tab.label)$($C.r)$(if ($s.Layout.zoomed) { "  $($C.mg)[ZOOM]$($C.r)" })"
    Write-Host ''
    Show-Map $s.Layout $s.Panes
    Write-Host ''
    Write-Host " $($C.dim)Abas do workspace:$($C.r)"
    foreach ($t in $s.Tabs) {
        $names = ($s.Panes | Where-Object tab_id -eq $t.tab_id | ForEach-Object { "$(($_.pane_id -split ':')[-1]) $(Get-PaneName $_)" }) -join ', '
        $mark = if ($t.tab_id -eq $s.Pane.tab_id) { "$($C.ye)>$($C.r)" } else { ' ' }
        $foc = if ($t.focused) { " $($C.gr)(visivel)$($C.r)" } else { '' }
        Write-Host ("  {0} {1,2}  {2,-16} {3}{4}" -f $mark, $t.number, $t.label, "$($C.dim)$names$($C.r)", $foc)
    }
    Write-Host ''
    Write-Host " $($C.dim)Criar e organizar:$($C.r)"
    Write-Host " $($C.cy)[d]$($C.r) Novo painel (setas)       $($C.cy)[l]$($C.r) Criar N paineis com layout"
    Write-Host " $($C.cy)[o]$($C.r) Reorganizar esta aba      $($C.cy)[j]$($C.r) Juntar paineis de outras abas"
    Write-Host " $($C.dim)Mover e ajustar:$($C.r)"
    Write-Host " $($C.cy)[m]$($C.r) Mover para outra aba      $($C.cy)[n]$($C.r) Tirar para aba nova"
    Write-Host " $($C.cy)[r]$($C.r) Redimensionar (setas)     $($C.cy)[=]$($C.r) Igualar divisao (50/50)"
    Write-Host " $($C.cy)[t]$($C.r) Trocar com vizinho        $($C.cy)[z]$($C.r) Zoom liga/desliga"
    Write-Host " $($C.cy)[s]$($C.r) Escolher painel alvo      $($C.cy)[a]$($C.r) Ir para aba"
    Write-Host " $($C.cy)[e]$($C.r) Renomear aba/painel       $($C.cy)[c]$($C.r) Nova aba"
    Write-Host " $($C.cy)[x]$($C.r) Fechar painel             $($C.cy)[q]$($C.r) Sair (ou Esc)"
    if ($script:Msg) { Write-Host ''; Write-Host " $script:Msg" }
    $script:Msg = ''
}

function Read-Choice([string]$prompt) {
    $v = Read-Host " $prompt (Enter cancela)"
    if ($null -eq $v) { return '' }
    return $v.Trim()
}

function Select-Tab($s, [string]$prompt, [switch]$ExcludeCurrent) {
    $list = @($s.Tabs | Where-Object { -not $ExcludeCurrent -or $_.tab_id -ne $s.Pane.tab_id })
    if (-not $list) { $script:Msg = "$($C.rd)Nao ha outra aba.$($C.r)"; return $null }
    $v = Read-Choice "$prompt - numero da aba ($(($list.number) -join ', '))"
    if (-not $v) { return $null }
    $t = $list | Where-Object { "$($_.number)" -eq $v } | Select-Object -First 1
    if (-not $t) { $script:Msg = "$($C.rd)Aba $v nao existe.$($C.r)" }
    return $t
}

function Read-Direction([string]$prompt, [switch]$Four) {
    Write-Host " $prompt $($C.dim)(Esc cancela)$($C.r)"
    while ($true) {
        $k = [Console]::ReadKey($true)
        switch ($k.Key) {
            'RightArrow' { return 'right' }
            'DownArrow' { return 'down' }
            'LeftArrow' { if ($Four) { return 'left' } }
            'UpArrow' { if ($Four) { return 'up' } }
            'Escape' { return $null }
        }
    }
}

# Move o painel; se o herdr recusar por zoom, tira o zoom das abas envolvidas e tenta de novo
function Invoke-Move($s, [string[]]$moveArgs, [string]$targetTabId) {
    $r = Invoke-Herdr pane move $script:PaneId @moveArgs
    if (-not $r.move_result.changed -and $r.move_result.reason -eq 'zoomed_tab') {
        Invoke-Herdr pane zoom $script:PaneId --off | Out-Null
        if ($targetTabId) {
            foreach ($p in ($s.Panes | Where-Object tab_id -eq $targetTabId)) { Invoke-Herdr pane zoom $p.pane_id --off | Out-Null }
        }
        $r = Invoke-Herdr pane move $script:PaneId @moveArgs
    }
    if (-not $r.move_result.changed) {
        throw "o herdr nao moveu o painel (motivo: $($r.move_result.reason))"
    }
    $script:PaneId = $r.move_result.pane.pane_id
}

function Move-ToTab($s) {
    $t = Select-Tab $s 'Mover para' -ExcludeCurrent
    if (-not $t) { return }
    $dir = Read-Direction "Posicao: $([char]0x2192) ao lado (divisao vertical)   $([char]0x2193) embaixo"
    if (-not $dir) { return }
    $targets = @($s.Panes | Where-Object tab_id -eq $t.tab_id)
    $argsMove = @('--tab', $t.tab_id, '--split', $dir, '--ratio', '0.5', '--focus')
    if ($targets.Count -gt 1) {
        Write-Host " Ao lado de qual painel da aba $($t.number)?"
        foreach ($p in $targets) { Write-Host "   $(($p.pane_id -split ':')[-1])  $(Get-PaneName $p)" }
        $v = Read-Choice 'Painel (ex.: p5)'
        if (-not $v) { return }
        $tp = $targets | Where-Object { ($_.pane_id -split ':')[-1] -eq $v -or $_.pane_id -eq $v } | Select-Object -First 1
        if (-not $tp) { $script:Msg = "$($C.rd)Painel $v nao esta nessa aba.$($C.r)"; return }
        $argsMove += @('--target-pane', $tp.pane_id)
    }
    Invoke-Move $s $argsMove $t.tab_id
    $script:Msg = "$($C.gr)Painel movido para a aba $($t.number) $($t.label).$($C.r)"
}

function Move-ToNewTab($s) {
    $label = Read-Choice 'Nome da aba nova (Enter = nome do painel)'
    if (-not $label) { $label = Get-PaneName $s.Pane }
    Invoke-Move $s @('--new-tab', '--label', $label, '--focus') $null
    $script:Msg = "$($C.gr)Painel levado para a aba nova '$label'.$($C.r)"
}

function Resize-Loop {
    while ($true) {
        $s = Get-State
        Show-Screen $s
        $ratios = ($s.Layout.splits | ForEach-Object { '{0} {1:P0}' -f $(if ($_.direction -eq 'right') { 'vertical' } else { 'horizontal' }), $_.ratio }) -join ' | '
        Write-Host ''
        Write-Host " $($C.b)Redimensionar:$($C.r) setas movem a borda 5%, Shift+setas 1%. Enter ou Esc termina."
        Write-Host " $($C.dim)Divisoes: $ratios$($C.r)"
        if (-not $s.Layout.splits) { $script:Msg = "$($C.rd)Essa aba tem um painel so.$($C.r)"; return }
        $k = [Console]::ReadKey($true)
        $amt = if ($k.Modifiers -band [ConsoleModifiers]::Shift) { '0.01' } else { '0.05' }
        $dir = switch ($k.Key) { 'LeftArrow' { 'left' } 'RightArrow' { 'right' } 'UpArrow' { 'up' } 'DownArrow' { 'down' } 'Enter' { 'fim' } 'Escape' { 'fim' } default { $null } }
        if ($dir -eq 'fim') { return }
        if ($dir) {
            try { Invoke-Herdr pane resize --pane $script:PaneId --direction $dir --amount $amt | Out-Null } catch { }
        }
    }
}

function Set-Equal($s) {
    $splits = @($s.Layout.splits)
    if ($splits.Count -ne 1) {
        $script:Msg = "$($C.rd)Igualar funciona em abas com uma divisao (2 paineis). Use [r] nas outras.$($C.r)"
        return
    }
    $d = 0.5 - [double]$splits[0].ratio
    if ([math]::Abs($d) -lt 0.005) { $script:Msg = 'Ja esta 50/50.'; return }
    $dir = if ($splits[0].direction -eq 'right') { if ($d -gt 0) { 'right' } else { 'left' } } else { if ($d -gt 0) { 'down' } else { 'up' } }
    Invoke-Herdr pane resize --pane $script:PaneId --direction $dir --amount ([math]::Abs($d)).ToString([Globalization.CultureInfo]::InvariantCulture) | Out-Null
    $script:Msg = "$($C.gr)Divisao igualada.$($C.r)"
}

function Select-Pane($s) {
    Write-Host ''
    foreach ($p in $s.Panes) {
        $t = $s.Tabs | Where-Object tab_id -eq $p.tab_id
        Write-Host "   $(($p.pane_id -split ':')[-1])  $(Get-PaneName $p)  $($C.dim)aba $($t.number) $($t.label)$($C.r)"
    }
    $v = Read-Choice 'Painel alvo (ex.: p6)'
    if (-not $v) { return }
    $p = $s.Panes | Where-Object { ($_.pane_id -split ':')[-1] -eq $v -or $_.pane_id -eq $v } | Select-Object -First 1
    if ($p) { $script:PaneId = $p.pane_id } else { $script:Msg = "$($C.rd)Painel $v nao existe.$($C.r)" }
}

function Rename-Item2($s) {
    Write-Host " Renomear $($C.cy)[a]$($C.r) a aba ou $($C.cy)[p]$($C.r) o painel? $($C.dim)(Esc cancela)$($C.r)"
    $k = [Console]::ReadKey($true)
    if ($k.KeyChar -eq 'a') {
        $v = Read-Choice 'Novo nome da aba'
        if ($v) { Invoke-Herdr tab rename $s.Pane.tab_id $v | Out-Null; $script:Msg = "$($C.gr)Aba renomeada.$($C.r)" }
    } elseif ($k.KeyChar -eq 'p') {
        $v = Read-Choice 'Novo nome do painel (- limpa)'
        if ($v -eq '-') { Invoke-Herdr pane rename $script:PaneId --clear | Out-Null; $script:Msg = "$($C.gr)Nome do painel limpo.$($C.r)" }
        elseif ($v) { Invoke-Herdr pane rename $script:PaneId $v | Out-Null; $script:Msg = "$($C.gr)Painel renomeado.$($C.r)" }
    }
}

function Close-Pane($s) {
    $what = Get-PaneName $s.Pane
    $warn = if ($s.Pane.agent) { " $($C.rd)Isso encerra o agente $($s.Pane.agent) que roda nele.$($C.r)" } else { '' }
    Write-Host " Fechar o painel $($s.Pane.pane_id) ($what)?$warn"
    $v = Read-Choice 'Digite fechar para confirmar'
    if ($v -ne 'fechar') { $script:Msg = 'Nada foi fechado.'; return }
    Invoke-Herdr pane close $script:PaneId | Out-Null
    $script:PaneId = $null
    $script:Msg = "$($C.gr)Painel fechado.$($C.r)"
}

# ===== Criar paineis e layouts =====

function Format-Ratio([double]$r) { $r.ToString('0.####', [Globalization.CultureInfo]::InvariantCulture) }
function Get-Short([string]$id) { ($id -split ':')[-1] }

# Poe um item junto do painel ancora. 'new' cria um painel; um id move o painel existente.
# ratio = fatia que fica com o painel ancora.
function Add-PaneAt([string]$anchor, [string]$item, [string]$dir, [double]$ratio, [string]$tabId) {
    $rs = Format-Ratio $ratio
    if ($item -eq 'new') {
        return (Invoke-Herdr pane split $anchor --direction $dir --ratio $rs --no-focus).pane.pane_id
    }
    $r = Invoke-Herdr pane move $item --tab $tabId --target-pane $anchor --split $dir --ratio $rs --no-focus
    if (-not $r.move_result.changed -and $r.move_result.reason -eq 'zoomed_tab') {
        Invoke-Herdr pane zoom $item --off | Out-Null
        Invoke-Herdr pane zoom $anchor --off | Out-Null
        $r = Invoke-Herdr pane move $item --tab $tabId --target-pane $anchor --split $dir --ratio $rs --no-focus
    }
    if (-not $r.move_result.changed) { throw "nao consegui mover $(Get-Short $item) (motivo: $($r.move_result.reason))" }
    return $r.move_result.pane.pane_id
}

# Encadeia itens a partir da ancora, em partes iguais. Devolve os ids na ordem (ancora primeiro).
function Add-Chain([string]$anchor, $items, [string]$dir, [string]$tabId) {
    $items = @($items)
    $ids = [System.Collections.Generic.List[string]]::new(); $ids.Add($anchor)
    $cur = $anchor; $n = $items.Count + 1
    for ($i = 0; $i -lt $items.Count; $i++) {
        $cur = Add-PaneAt $cur $items[$i] $dir (1.0 / ($n - $i)) $tabId
        $ids.Add($cur)
    }
    return , $ids.ToArray()
}

# Monta o layout L com a ancora + itens. Devolve todos os ids, na ordem de leitura.
function Build-Layout([string]$anchor, $items, $L, [string]$tabId) {
    $items = @($items)
    if (-not $items) { return , @($anchor) }
    $rest = @($items | Select-Object -Skip 1)
    switch ($L.Kind) {
        'cols' { return , (Add-Chain $anchor $items 'right' $tabId) }
        'rows' { return , (Add-Chain $anchor $items 'down' $tabId) }
        'grid' {
            $all = @($anchor) + $items; $c = $L.Cols
            $heads = @(for ($i = $c; $i -lt $all.Count; $i += $c) { $all[$i] })
            $headIds = Add-Chain $anchor $heads 'down' $tabId
            $out = @()
            for ($row = 0; $row -lt $headIds.Count; $row++) {
                $members = @($all | Select-Object -Skip ($row * $c + 1) -First ($c - 1))
                $out += Add-Chain $headIds[$row] $members 'right' $tabId
            }
            return , $out
        }
        'main-right' {
            $first = Add-PaneAt $anchor $items[0] 'right' $L.Main $tabId
            return , (@($anchor) + (Add-Chain $first $rest 'down' $tabId))
        }
        'main-bottom' {
            $first = Add-PaneAt $anchor $items[0] 'down' $L.Main $tabId
            return , (@($anchor) + (Add-Chain $first $rest 'right' $tabId))
        }
    }
}

# Retangulos de previa (area 120x36) para k paineis no layout L
function Get-PreviewLayout($L, [int]$k) {
    $AW = 120.0; $AH = 36.0; $rects = @()
    for ($i = 0; $i -lt $k; $i++) {
        switch ($L.Kind) {
            'cols' { $x = $i * $AW / $k; $y = 0; $w = $AW / $k; $h = $AH }
            'rows' { $x = 0; $y = $i * $AH / $k; $w = $AW; $h = $AH / $k }
            'grid' {
                $c = $L.Cols; $r = [math]::Ceiling($k / $c); $row = [math]::Floor($i / $c)
                $m = [math]::Min($c, $k - $row * $c); $col = $i % $c
                $x = $col * $AW / $m; $w = $AW / $m; $y = $row * $AH / $r; $h = $AH / $r
            }
            'main-right' {
                if ($i -eq 0) { $x = 0; $y = 0; $w = $AW * $L.Main; $h = $AH }
                else { $x = $AW * $L.Main; $w = $AW - $x; $h = $AH / ($k - 1); $y = ($i - 1) * $h }
            }
            'main-bottom' {
                if ($i -eq 0) { $x = 0; $y = 0; $w = $AW; $h = $AH * $L.Main }
                else { $y = $AH * $L.Main; $h = $AH - $y; $w = $AW / ($k - 1); $x = ($i - 1) * $w }
            }
        }
        $rects += [pscustomobject]@{ pane_id = "n$i"; rect = [pscustomobject]@{ x = [int][math]::Round($x); y = [int][math]::Round($y); width = [int][math]::Round($w); height = [int][math]::Round($h) } }
    }
    [pscustomobject]@{ area = [pscustomobject]@{ x = 0; y = 0; width = 120; height = 36 }; panes = $rects }
}

# Pergunta o layout, mostra a previa e confirma. labels = nomes na ordem (o 1o e a ancora).
function Read-Layout([int]$k, [double]$areaW, [double]$areaH, [string[]]$labels) {
    while ($true) {
        Write-Host "$e[2J$e[H" -NoNewline
        Write-Host " $($C.b)$($C.cy)Layout para $k paineis$($C.r)"
        Write-Host ''
        Write-Host " $($C.cy)[1]$($C.r) Colunas lado a lado"
        Write-Host " $($C.cy)[2]$($C.r) Linhas empilhadas"
        Write-Host " $($C.cy)[3]$($C.r) Grade (voce escolhe quantas colunas)"
        Write-Host " $($C.cy)[4]$($C.r) Principal a esquerda + pilha a direita"
        Write-Host " $($C.cy)[5]$($C.r) Principal em cima + faixa embaixo"
        Write-Host " $($C.dim)Esc cancela$($C.r)"
        $key = [Console]::ReadKey($true)
        if ($key.Key -eq 'Escape') { return $null }
        $L = switch ($key.KeyChar) {
            '1' { @{ Kind = 'cols' } }
            '2' { @{ Kind = 'rows' } }
            '3' { @{ Kind = 'grid' } }
            '4' { @{ Kind = 'main-right' } }
            '5' { @{ Kind = 'main-bottom' } }
            default { $null }
        }
        if (-not $L) { continue }
        if ($L.Kind -eq 'grid') {
            $def = [int][math]::Ceiling([math]::Sqrt($k))
            $v = Read-Choice "Quantas colunas? (Enter = $def)"
            $L.Cols = if ($v -as [int]) { [math]::Max(1, [math]::Min([int]$v, $k)) } else { $def }
        }
        if ($L.Kind -like 'main-*') {
            $v = Read-Choice 'Tamanho do painel principal em % (Enter = 60)'
            $pct = if ($v -as [int]) { [math]::Max(20, [math]::Min([int]$v, 85)) } else { 60 }
            $L.Main = $pct / 100.0
        }
        $prev = Get-PreviewLayout $L $k
        $names = @{}; for ($i = 0; $i -lt $k; $i++) { $names["n$i"] = $labels[$i] }
        Write-Host ''
        Write-Host " $($C.dim)Previa:$($C.r)"
        Show-Map $prev $null $names
        $minW = ($prev.panes | ForEach-Object { $_.rect.width } | Measure-Object -Minimum).Minimum * $areaW / 120
        $minH = ($prev.panes | ForEach-Object { $_.rect.height } | Measure-Object -Minimum).Minimum * $areaH / 36
        if ($minW -lt 20 -or $minH -lt 5) {
            Write-Host " $($C.rd)Atencao: o menor painel teria uns $([int]$minW) x $([int]$minH) caracteres; vai ficar apertado.$($C.r)"
        }
        Write-Host " $($C.cy)Enter$($C.r) aplica   $($C.cy)qualquer outra tecla$($C.r) escolhe outro layout   $($C.cy)Esc$($C.r) cancela"
        $key = [Console]::ReadKey($true)
        if ($key.Key -eq 'Enter') { return $L }
        if ($key.Key -eq 'Escape') { return $null }
    }
}

function Set-Command([string[]]$ids) {
    if (-not $ids) { return }
    $cmd = Read-Choice "Comando para rodar no(s) $($ids.Count) painel(is) novo(s), ex.: claude (Enter = so o shell)"
    if (-not $cmd) { return }
    foreach ($id in $ids) { Invoke-Herdr pane run $id $cmd | Out-Null }
}

function Read-Percent([string]$prompt, [int]$default) {
    $v = Read-Choice "$prompt (Enter = $default)"
    if ($v -as [int]) { return [math]::Max(10, [math]::Min([int]$v, 90)) }
    return $default
}

function New-OnePane($s) {
    $dir = Read-Direction "Novo painel: $([char]0x2192) a direita  $([char]0x2193) embaixo  $([char]0x2190) a esquerda  $([char]0x2191) em cima" -Four
    if (-not $dir) { return }
    $pct = Read-Percent 'Tamanho do painel novo em %' 50
    Invoke-Herdr pane zoom $script:PaneId --off | Out-Null
    $split = if ($dir -in 'right', 'left') { 'right' } else { 'down' }
    if ($dir -in 'right', 'down') {
        $new = Add-PaneAt $script:PaneId 'new' $split (1 - $pct / 100.0) $s.Pane.tab_id
    } else {
        # o herdr so divide para a direita/baixo: cria o painel do outro lado e troca de lugar
        $new = Add-PaneAt $script:PaneId 'new' $split ($pct / 100.0) $s.Pane.tab_id
        Invoke-Herdr pane swap --source-pane $new --target-pane $script:PaneId | Out-Null
    }
    Set-Command @($new)
    $script:Msg = "$($C.gr)Painel $(Get-Short $new) criado.$($C.r)"
}

function New-LayoutPanes($s) {
    $v = Read-Choice 'Quantos paineis no total? (2 a 16)'
    if (-not $v) { return }
    $k = $v -as [int]
    if (-not $k -or $k -lt 2 -or $k -gt 16) { $script:Msg = "$($C.rd)Use um numero de 2 a 16.$($C.r)"; return }
    Write-Host " Onde? $($C.cy)[a]$($C.r) aqui, dividindo o painel alvo   $($C.cy)[n]$($C.r) numa aba nova   $($C.dim)(Esc cancela)$($C.r)"
    $where = $null
    while (-not $where) {
        $key = [Console]::ReadKey($true)
        if ($key.Key -eq 'Escape') { return }
        if ($key.KeyChar -in 'a', 'n') { $where = "$($key.KeyChar)" }
    }
    if ($where -eq 'a') {
        $rect = ($s.Layout.panes | Where-Object pane_id -eq $script:PaneId).rect
        $labels = @("1 $(Get-PaneName $s.Pane)") + @(2..$k | ForEach-Object { "$_ novo" })
        $L = Read-Layout $k $rect.width $rect.height $labels
    } else {
        $labels = @(1..$k | ForEach-Object { "$_ novo" })
        $L = Read-Layout $k $s.Layout.area.width $s.Layout.area.height $labels
    }
    if (-not $L) { return }
    $items = @(1..($k - 1) | ForEach-Object { 'new' })
    if ($where -eq 'a') {
        Invoke-Herdr pane zoom $script:PaneId --off | Out-Null
        $ids = Build-Layout $script:PaneId $items $L $s.Pane.tab_id
        Set-Command @($ids | Where-Object { $_ -ne $script:PaneId })
        $script:Msg = "$($C.gr)$($k - 1) paineis novos criados nesta aba.$($C.r)"
    } else {
        $label = Read-Choice 'Nome da aba nova (Enter = layout)'
        if (-not $label) { $label = 'layout' }
        $t = Invoke-Herdr tab create --workspace $s.Ws --label $label --no-focus
        $ids = Build-Layout $t.root_pane.pane_id $items $L $t.tab.tab_id
        Set-Command @($ids)
        Invoke-Herdr tab focus $t.tab.tab_id | Out-Null
        $script:PaneId = $t.root_pane.pane_id
        $script:Msg = "$($C.gr)Aba '$label' criada com $k paineis.$($C.r)"
    }
}

# Reorganiza a aba do painel alvo no layout escolhido, trazendo tambem os paineis de $incoming.
# O herdr nao move painel dentro da mesma aba, entao os outros paineis saem para abas
# temporarias e voltam ja no lugar; as abas temporarias somem sozinhas quando esvaziam.
function Rebuild-Tab($s, [string[]]$incoming) {
    $tabId = $s.Pane.tab_id
    $others = @($s.Layout.panes | Where-Object pane_id -ne $script:PaneId |
        Sort-Object { $_.rect.y }, { $_.rect.x } | ForEach-Object pane_id)
    $all = @($others) + @($incoming | Where-Object { $_ })
    if (-not $all) {
        $script:Msg = "$($C.rd)Esta aba so tem um painel. Use [d] ou [l] para criar mais, ou [j] para trazer de outras abas.$($C.r)"
        return
    }
    $labels = @("$(Get-Short $script:PaneId) $(Get-PaneName $s.Pane)") +
        @($all | ForEach-Object { $id = $_; "$(Get-Short $id) $(Get-PaneName ($s.Panes | Where-Object pane_id -eq $id))" })
    $L = Read-Layout ($all.Count + 1) $s.Layout.area.width $s.Layout.area.height $labels
    if (-not $L) { return }
    Invoke-Herdr pane zoom $script:PaneId --off | Out-Null
    try {
        foreach ($o in $others) {
            $r = Invoke-Herdr pane move $o --new-tab --label 'temp-reorganizar' --no-focus
            if (-not $r.move_result.changed) { throw "nao consegui tirar $(Get-Short $o) da aba (motivo: $($r.move_result.reason))" }
        }
        Build-Layout $script:PaneId $all $L $tabId | Out-Null
    } catch {
        throw "$_. Paineis que nao voltaram estao em abas 'temp-reorganizar'; use [j] para traze-los."
    }
    $script:Msg = "$($C.gr)Aba reorganizada com $($all.Count + 1) paineis.$($C.r)"
}

function Join-Panes($s) {
    $tabId = $s.Pane.tab_id
    $otherTabs = @($s.Tabs | Where-Object tab_id -ne $tabId)
    if (-not $otherTabs) { $script:Msg = "$($C.rd)Nao ha outras abas.$($C.r)"; return }
    Write-Host ''
    foreach ($t in $otherTabs) {
        $names = ($s.Panes | Where-Object tab_id -eq $t.tab_id | ForEach-Object { "$(Get-Short $_.pane_id) $(Get-PaneName $_)" }) -join ', '
        Write-Host "   aba $($t.number) $($t.label): $($C.dim)$names$($C.r)"
    }
    $v = Read-Choice 'Quais trazer? ex.: p5 p6, ou a5 para todos da aba 5'
    if (-not $v) { return }
    $ids = [System.Collections.Generic.List[string]]::new()
    foreach ($tok in ($v -split '[\s,;]+' | Where-Object { $_ })) {
        if ($tok -match '^a(\d+)$') {
            $t = $otherTabs | Where-Object { "$($_.number)" -eq $Matches[1] }
            if (-not $t) { $script:Msg = "$($C.rd)Aba $($Matches[1]) nao existe ou e esta aba.$($C.r)"; return }
            $s.Panes | Where-Object tab_id -eq $t.tab_id | ForEach-Object { if (-not $ids.Contains($_.pane_id)) { $ids.Add($_.pane_id) } }
        } else {
            $p = $s.Panes | Where-Object { (Get-Short $_.pane_id) -eq $tok -or $_.pane_id -eq $tok } | Select-Object -First 1
            if (-not $p -or $p.tab_id -eq $tabId) { $script:Msg = "$($C.rd)Painel $tok nao existe ou ja esta nesta aba.$($C.r)"; return }
            if (-not $ids.Contains($p.pane_id)) { $ids.Add($p.pane_id) }
        }
    }
    Rebuild-Tab $s $ids.ToArray()
}

# --- laco principal ---
while ($true) {
    try { $s = Get-State }
    catch { Write-Host " $($C.rd)Erro ao ler o estado do herdr: $_$($C.r)"; Start-Sleep 3; exit 1 }
    Show-Screen $s
    $k = [Console]::ReadKey($true)
    try {
        switch -CaseSensitive ($k.KeyChar) {
            'd' { New-OnePane $s }
            'l' { New-LayoutPanes $s }
            'o' { Rebuild-Tab $s @() }
            'j' { Join-Panes $s }
            'm' { Move-ToTab $s }
            'n' { Move-ToNewTab $s }
            'r' { Resize-Loop }
            '=' { Set-Equal $s }
            't' {
                $d = Read-Direction 'Trocar com o vizinho em qual direcao? (setas)' -Four
                if ($d) { Invoke-Herdr pane swap --pane $script:PaneId --direction $d | Out-Null; $script:Msg = "$($C.gr)Paineis trocados.$($C.r)" }
            }
            'z' { Invoke-Herdr pane zoom $script:PaneId --toggle | Out-Null }
            's' { Select-Pane $s }
            'a' { $t = Select-Tab $s 'Ir para'; if ($t) { Invoke-Herdr tab focus $t.tab_id | Out-Null } }
            'e' { Rename-Item2 $s }
            'c' {
                $v = Read-Choice 'Nome da aba nova'
                if ($v) { Invoke-Herdr tab create --workspace $s.Ws --label $v --focus | Out-Null; $script:Msg = "$($C.gr)Aba '$v' criada.$($C.r)" }
            }
            'x' { Close-Pane $s }
            'q' { exit 0 }
        }
        if ($k.Key -eq 'Escape') { exit 0 }
    } catch {
        $script:Msg = "$($C.rd)Erro: $_$($C.r)"
    }
}
