# herdr-pane-manager

> **English summary:** a keyboard-driven popup for [herdr](https://herdr.dev) (the terminal workspace manager for AI coding agents) that creates panes, builds layouts (columns, rows, grid, main + stack), reorganizes a tab, joins panes from other tabs, moves panes between tabs, resizes, swaps, zooms and renames. herdr has no built-in UI to move a pane between tabs; this wraps its CLI (`herdr pane move`, `pane split`, `pane resize`…) in a popup bound to `prefix+m`. UI text is in Brazilian Portuguese. AI agents: read [AGENTS.md](AGENTS.md) to install it for a user.

Gerenciador de painéis e abas para o [herdr](https://herdr.dev), aberto num popup com um atalho (`Ctrl+b` `m`).

O herdr não tem jeito, nem por clique nem por atalho, de mover um painel de uma aba para outra ou de montar vários painéis de uma vez. A linha de comando dele tem as peças (`herdr pane move`, `pane split`, `pane resize`), e este script junta tudo num menu de teclas.

## O que dá para fazer

O popup mostra um mapa da aba atual com o painel alvo em amarelo, a lista das abas com os painéis de cada uma, e o menu:

| Tecla | Ação |
|---|---|
| `d` | **Novo painel** ao lado do painel alvo: `→` direita, `↓` embaixo, `←` esquerda, `↑` em cima. Pergunta o tamanho em % |
| `l` | **Criar N painéis de uma vez** (2 a 16), dividindo o painel alvo ou numa aba nova, num dos layouts abaixo |
| `o` | **Reorganizar a aba atual** num dos layouts, sem fechar nem reiniciar nada |
| `j` | **Juntar painéis de outras abas** nesta aba (`p5 p6`, ou `a5` para todos da aba 5), já num layout |
| `m` | Mover o painel para outra aba, ao lado (`→`) ou embaixo (`↓`) |
| `n` | Tirar o painel para uma aba nova |
| `r` | Redimensionar: setas movem a borda 5%, `Shift`+setas 1% |
| `=` | Igualar a divisão em 50/50 (abas com 2 painéis) |
| `t` | Trocar de lugar com o painel vizinho (setas) |
| `z` | Zoom liga/desliga |
| `s` | Escolher outro painel alvo (o padrão é o painel ativo) |
| `a` / `c` | Ir para uma aba / criar aba nova |
| `e` | Renomear a aba ou o painel |
| `x` | Fechar o painel (pede para digitar `fechar`; avisa se há agente rodando) |
| `q` / `Esc` | Sair |

**Layouts** (para `l`, `o` e `j`), em partes iguais:

1. Colunas lado a lado
2. Linhas empilhadas
3. Grade, com o número de colunas que você escolher
4. Principal à esquerda + pilha à direita (tamanho do principal ajustável)
5. Principal em cima + faixa embaixo

Antes de aplicar, o popup desenha uma prévia e avisa se algum painel ficaria pequeno demais. Ao criar painéis (`d` e `l`), dá para rodar um comando em todos os novos, por exemplo `claude` para abrir um agente em cada um.

## Requisitos

- herdr **0.7.0 ou mais novo** (`herdr --version`; atualize com `herdr update`)
- PowerShell 7 (`pwsh`). No Windows: `winget install Microsoft.PowerShell`. No macOS: `brew install powershell`. No Linux: [instruções da Microsoft](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-linux)

Testado no Windows 11 com herdr 0.9.5 e PowerShell 7.7. No macOS e no Linux o instalador e o script foram escritos para funcionar, mas ainda não foram testados.

## Instalação

```sh
git clone https://github.com/tsnthiago/herdr-pane-manager.git
cd herdr-pane-manager
pwsh ./install.ps1
```

O instalador:

1. confere o herdr e o PowerShell;
2. copia `painel.ps1` para a pasta `scripts/` ao lado do `config.toml` do herdr (`%APPDATA%\herdr\` no Windows, `~/.config/herdr/` no macOS e Linux, ou a pasta de `HERDR_CONFIG_PATH`);
3. faz backup do `config.toml` e acrescenta o atalho entre os marcadores `# >>> herdr-pane-manager >>>` e `# <<< herdr-pane-manager <<<`;
4. valida com `herdr config check` (se falhar, restaura o backup) e recarrega o herdr.

Rodar de novo atualiza o script e o bloco sem duplicar nada.

Opções:

```sh
pwsh ./install.ps1 -Key 'prefix+alt+m'   # outro atalho
pwsh ./install.ps1 -Width '80%' -Height '95%'   # tamanho do popup
pwsh ./install.ps1 -Force                # instala mesmo se o atalho já for usado
pwsh ./install.ps1 -Uninstall            # remove o atalho e o script
```

Se o atalho escolhido já for usado pelo herdr ou pelo seu `config.toml`, o instalador para e avisa.

## Uso

1. No herdr, vá até o painel que quer mexer e aperte `Ctrl+b` e depois `m` (ou o atalho que você escolheu).
2. Aperte a tecla da ação. Perguntas que pedem texto aceitam Enter vazio para cancelar; `Esc` cancela as escolhas por setas e layouts.
3. `q` ou `Esc` fecha o popup.

O atalho também aparece na ajuda do herdr (`Ctrl+b` `?`).

Exemplos:

- **Duas abas lado a lado numa só:** na aba A, `Ctrl+b m`, `j`, digite `a2` (aba 2), escolha `1` (colunas), Enter.
- **Quatro agentes em grade numa aba nova:** `Ctrl+b m`, `l`, `4`, `n`, `3` (grade), Enter, dê um nome, digite `claude`.
- **Tirar um painel para a própria aba:** no painel, `Ctrl+b m`, `n`.

## Como funciona e limitações

- Tudo é feito pela CLI do herdr. O script lê o estado com `herdr tab list`, `pane list` e `pane layout`.
- O herdr só divide para a direita ou para baixo. Para criar à esquerda ou em cima, o script cria do outro lado e troca os painéis de lugar.
- O herdr não move um painel dentro da mesma aba. Para reorganizar, o script tira os outros painéis por um instante para abas temporárias chamadas `temp-reorganizar` e os traz de volta já no lugar. Os programas e agentes nos painéis continuam rodando. Se algo falhar no meio, os painéis ficam nessas abas e `j` os traz de volta.
- O herdr recusa mover um painel de uma aba com zoom. O script tira o zoom e tenta de novo.
- "Igualar" (`=`) só funciona em abas com uma divisão. Para mais painéis, use `o` (reorganizar), que monta tudo em partes iguais.
- Ao mover ou criar, a aba visível pode mudar para onde o painel foi.

## Teste

Com o herdr aberto:

```sh
pwsh ./tests/smoke.ps1
```

O teste cria duas abas de rascunho (`smoke-runner` e `smoke-alvo`), roda o menu, aperta teclas por `herdr pane send-keys` e confere as posições reais dos painéis. No fim fecha as abas de rascunho e volta para a aba em que você estava.

## Licença

MIT. Veja [LICENSE](LICENSE).
