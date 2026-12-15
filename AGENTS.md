# AGENTS.md

Instruções para agentes de IA (Claude Code, Codex, Gemini CLI, Cursor, Antigravity e outros) que vão **instalar o herdr-pane-manager no herdr de um usuário** e **ensinar o usuário a usar**. A documentação para pessoas está no [README.md](README.md).

## O que é

Um script PowerShell (`painel.ps1`) que abre como popup no [herdr](https://herdr.dev) por um atalho (padrão `prefix+m`, ou seja, `Ctrl+b` `m`). Ele cria painéis, monta layouts, reorganiza abas, junta painéis de outras abas, move painéis entre abas, redimensiona, troca, faz zoom e renomeia. Tudo isso usando a CLI do herdr. O `install.ps1` copia o script e grava o atalho no `config.toml` do herdr.

## Instalar: passo a passo

Siga na ordem. Pare e informe o usuário se um passo falhar. Não contorne o erro editando arquivos à mão sem explicar.

1. **Confirme que o herdr existe e a versão.** Rode `herdr --version`. Precisa ser 0.7.0 ou mais novo. Se for mais antigo, proponha `herdr update` e peça a confirmação do usuário antes, porque isso atualiza um programa dele.
2. **Confirme o PowerShell 7.** Rode `pwsh --version`. Se não existir, diga como instalar e peça a confirmação antes de instalar qualquer coisa:
   - Windows: `winget install Microsoft.PowerShell`
   - macOS: `brew install powershell`
   - Linux: https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-linux
3. **Pegue o código.** Use `git clone https://github.com/tsnthiago/herdr-pane-manager.git` numa pasta do usuário, ou use a pasta em que você já está, se for este repositório.
4. **Leia o `install.ps1` antes de rodar.** Ele altera o `config.toml` do usuário: faz backup, acrescenta um bloco entre marcadores, valida com `herdr config check` e restaura o backup se a validação falhar.
5. **Escolha o atalho.** O padrão `prefix+m` não conflita com os atalhos padrão do herdr 0.9.5. Se o usuário pediu outro atalho, passe `-Key '<atalho>'`. A sintaxe é a do herdr: `prefix+x`, `prefix+alt+x`, `ctrl+shift+x`. Evite teclas sem modificador, que capturam a digitação.
6. **Instale** de dentro da pasta do repositório:
   ```sh
   pwsh ./install.ps1            # ou: pwsh ./install.ps1 -Key 'prefix+alt+m'
   ```
   - Se ele disser que o atalho já é usado, **não use `-Force` por conta própria.** Mostre o conflito ao usuário e pergunte se quer outro atalho ou se aceita substituir.
   - Se ele avisar que não conseguiu recarregar o servidor, o herdr não está rodando. Tudo bem: o atalho vale na próxima vez que o herdr abrir. Se estiver rodando, rode `herdr server reload-config`.
7. **Verifique:**
   - `herdr config check` deve responder `config: ok`.
   - O `config.toml` deve ter **um** bloco entre `# >>> herdr-pane-manager >>>` e `# <<< herdr-pane-manager <<<`. O arquivo fica em `%APPDATA%\herdr\config.toml` no Windows, em `~/.config/herdr/config.toml` no macOS e Linux, ou no caminho de `HERDR_CONFIG_PATH`.
   - O script instalado deve existir em `<pasta do config.toml>/scripts/painel.ps1`.
   - Opcional, se o herdr estiver rodando e o usuário concordar: rode `pwsh ./tests/smoke.ps1`. O teste cria duas abas temporárias, pode trocar a aba visível por alguns segundos, e fecha tudo no fim. Ele deve terminar com `Smoke test passou.`
8. **Diga o que foi feito:** onde o script ficou, qual atalho foi gravado, onde está o backup do `config.toml` (o instalador imprime o caminho) e se o teste rodou.

Você não consegue apertar o atalho na interface do herdr. Diga ao usuário que **ele** deve testar com `Ctrl+b` `m` e não afirme que o popup abriu.

## Atualizar e desinstalar

- **Atualizar:** `git pull` e depois `pwsh ./install.ps1` de novo, com o mesmo `-Key` se o atalho não for o padrão. Reinstalar substitui o bloco, não duplica.
- **Desinstalar:** `pwsh ./install.ps1 -Uninstall`. Remove o bloco do `config.toml` (com backup) e o script instalado.

## Ensinar o usuário a usar

Explique de forma curta, com o atalho que foi realmente instalado:

1. Vá até o painel que quer mexer e aperte `Ctrl+b` e depois `m`. O popup mostra um mapa da aba (o painel alvo em amarelo), as abas e o menu.
2. As ações principais:
   - `d`: novo painel ao lado (setas escolhem o lado; pergunta o tamanho em %)
   - `l`: criar N painéis de uma vez, aqui ou numa aba nova, num layout
   - `o`: reorganizar a aba atual num layout
   - `j`: juntar painéis de outras abas aqui (`p5 p6` ou `a5` para a aba 5 inteira)
   - `m`: mover o painel para outra aba; `n`: tirar o painel para uma aba nova
   - `r`: redimensionar com as setas; `=`: igualar 50/50; `t`: trocar com o vizinho; `z`: zoom
   - `s`: escolher outro painel; `a`: ir para aba; `c`: nova aba; `e`: renomear; `x`: fechar painel
   - `q` ou `Esc`: sair
3. Layouts: colunas, linhas, grade, principal + pilha à direita e principal + faixa embaixo. O popup mostra uma prévia antes de aplicar.
4. Dica: ao criar painéis, dá para digitar um comando (ex.: `claude`) para rodar em todos os novos.

Para um pedido específico ("quero as abas X e Y lado a lado"), traduza em teclas. Por exemplo: na aba X, `Ctrl+b m`, `j`, `a<número da aba Y>`, `1` (colunas), Enter. Os números das abas aparecem na lista do popup e em `herdr tab list`.

## Problemas comuns

| Sintoma | Causa provável e o que fazer |
|---|---|
| O atalho não faz nada | O servidor não recarregou: rode `herdr server reload-config`. Confira o bloco no `config.toml` e se `herdr config check` dá `ok` |
| O popup abre e fecha na hora | `pwsh` não está no PATH do processo do herdr, ou o caminho do script no bloco está errado. Rode à mão o comando que está no campo `command` do bloco |
| "herdr nao moveu o painel (motivo: ...)" | O herdr recusou o movimento. `same_tab`: o destino é a mesma aba (use `o`). `zoomed_tab` já é tratado automaticamente |
| Sobrou uma aba `temp-reorganizar` | Uma reorganização falhou no meio. Na aba certa, use `j` e `a<número>` para trazer os painéis de volta |
| Caracteres estranhos no mapa | O terminal não está em UTF-8. O script força UTF-8 na saída; em último caso, use outro terminal |

## Desenvolvimento

- `painel.ps1` é o único arquivo instalado. Ele recebe do herdr `HERDR_ACTIVE_PANE_ID` e `HERDR_BIN_PATH`; para testar fora do popup, passe `-PaneId <id>`.
- O PowerShell não diferencia maiúsculas de minúsculas em nomes de variáveis: `$w` e `$W` são a mesma variável. Esse erro já apareceu duas vezes neste projeto.
- Depois de mudar o script, rode `pwsh ./tests/smoke.ps1` com o herdr aberto e reinstale com `pwsh ./install.ps1`.
- Referência da CLI do herdr: `herdr pane --help`, `herdr tab --help`, https://herdr.dev/llms.txt.
