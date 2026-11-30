# Extensões do GNOME Shell

| UUID | Origem | Função |
|---|---|---|
| `blur-my-shell@aunetx` | extensions.gnome.org | vidro na barra, dock, menus, visão geral, bloqueio e terminal |
| `clipboard-indicator@tudmotu.com` | extensions.gnome.org | histórico da área de transferência em `$CLIPBOARD_KEY` |
| `dock-peek@setup-ubuntu` | gerada pelo script | mostra a dock por `$DOCK_PEEK_MS` ms ao trocar de área |
| `ubuntu-dock@ubuntu.com`, `tiling-assistant@ubuntu.com` | pacote `gnome-shell-ubuntu-extensions` | são do Ubuntu e ligadas pelo modo de sessão; o script só configura, não instala |
| `tilingshell@ferrarodomenico.com` | *aposentada* | instalada por versões anteriores; é removida (ver abaixo) |

As listas ficam em constantes no topo do script: `EXTENSIONS` (baixadas da loja) e `RETIRED_EXTENSIONS` (para remover).

## Instalação (`ego_install`)

Um trecho em Python usa a mesma API do `gext`, sem depender dele:

1. `GET https://extensions.gnome.org/extension-info/?uuid=…&shell_version=<versão>` devolve o `download_url` da versão compatível;
2. baixa o zip, tentando 3 vezes em erro de rede ou HTTP 5xx; um 404 quer dizer que não há versão para este GNOME;
3. recusa zips com caminhos que saiam da pasta de destino (zip slip) e pacotes sem `metadata.json`;
4. extrai para `<uuid>.tmp` e renomeia de uma vez para `~/.local/share/gnome-shell/extensions/<uuid>`.

Se a extensão já estiver instalada, o download é pulado: com o app Extensões presente, o próprio Shell cuida das atualizações. Depois o script compila os schemas, se for preciso, avisa caso o `metadata.json` não declare o GNOME atual e ativa tudo:

- `org.gnome.shell enabled-extensions` += extensões ok;
- `org.gnome.shell disabled-extensions` -= extensões ok;
- `org.gnome.shell disable-user-extensions` = `false`.

Extensões recém-baixadas só carregam depois de logout/login (no Wayland não dá para reiniciar o Shell).

## Extensões aposentadas (`remove_retired_extensions`)

Uma extensão de `RETIRED_EXTENSIONS` só é removida se **não** existia antes do primeiro backup (`~/setup-ubuntu-backup/original/extensions-before.txt`). Ao remover, o script tira o UUID de `enabled-extensions`, apaga a pasta e limpa o dconf dela.

Caso atual: o Tiling Shell saiu e o **Tiling Assistant do Ubuntu** volta a ser ativado (Super+setas, arrastar janelas para as bordas). A exceção é quando ele já estava desligado no backup original.

## Blur my Shell

### Pipelines

O script cria três pipelines próprios e não mexe nos que você tiver criado:

| ID | Nome | Efeitos | Usado em |
|---|---|---|---|
| `pipeline_setup_glass_dock` | Liquid Glass claro | `luminosity` (sat. 1.15) → `refraction` (blur `$GLASS_BLUR`, véu branco 0.12 ou `$GLASS_TINT` a 0.25; com paleta, o tom é a primária da variante escura, nos dois modos; na `neutro`, grafite no escuro e branco no claro) → `noise` | barra de cima, dock, pastas de apps |
| `pipeline_setup_glass_popup` | Liquid Glass escuro / Vidro claro dos menus | `luminosity` (1.2) → `refraction` (blur 18; véu escuro a 0.38 no modo escuro, claro a 0.55 no modo claro; com paleta, o véu é o fundo dela) → `noise` | menus, Configurações rápidas, calendário, notificações, Alt+Tab, OSDs, diálogos |
| `pipeline_setup_glass` | Vidro fosco | `dual_kawase_blur` (raio 40, brilho 0.85) → `color` (só com paleta: o fundo dela a 0.10) → `luminosity` (1.2) → `noise` | visão geral, tela de bloqueio, captura de tela, terminal |

O véu dos menus segue o modo aplicado pelo script, porque o texto do GNOME Shell é branco no modo escuro e escuro no claro. Se o modo for trocado depois pelo GNOME, rode o script de novo: sem `--escuro`/`--claro` ele usa o modo atual.

Reservas, conforme a versão instalada:
- **sem o efeito `refraction`:** a dock e o painel usam `dual_kawase_blur` (raio `GLASS_BLUR×2`) + `color`, e os popups usam `dual_kawase_blur` com brilho 0.6 no modo escuro (mais um `color` com o fundo da paleta a 0.25, se houver) ou brilho 1.0 com um `color` claro a 0.55 no modo claro;
- **sem os efeitos básicos** (`dual_kawase_blur luminosity color noise`, presentes a partir da v76): tudo usa `pipeline_default`, e o resumo fala em "blur padrão do Blur my Shell" em vez de Liquid Glass. O mesmo acontece se a criação dos pipelines falhar.

Para saber quais efeitos existem, `blur_has` procura as definições nos `.js` da extensão instalada.

### Ajustes por componente

- `panel`, `dash-to-dock`, `popup`: `static-blur false` (o blur dinâmico desfoca também as janelas que passam por baixo) e `override-background true`. Na dock, `style-dash-to-dock 0`.
- `popup`: liga `blur-<x>` para menus, submenus, quick-settings, calendar, notifications, switchers, osds, dialogs, behind-dialogs, screenshot, resize-popups, candidates e keyboard, **se a chave existir** na versão instalada (`bms_set`).
- `applications` (com `TERMINAL_BLUR=1`): blur só para o terminal (`enable-all false` + whitelist com o WM_CLASS dele), `opacity 255` para o texto ficar 100% opaco, sem opacidade dinâmica nem blur na visão geral.

## Clipboard Indicator

`enable-keybindings true`, `toggle-menu ['$CLIPBOARD_KEY']`, `history-size 50`, `move-item-first true`.
Como Super+V abria a lista de notificações por padrão, o script tira esse atalho de `org.gnome.shell.keybindings toggle-message-tray`. As notificações continuam em Super+M.

## dock-peek (extensão local)

É gerada em `~/.local/share/gnome-shell/extensions/dock-peek@setup-ubuntu/`, com `metadata.json` e `extension.js` escritos por `write_managed`.

Como funciona: ela escuta `active-workspace-changed` e, fora da visão geral, liga `requiresVisibility` nas dashes de todas as docks. É o mesmo pedido que a Ubuntu Dock usa para um app urgente, então a dock aparece mesmo com uma janela por cima. Depois de `PEEK_MS` ela solta o pedido, a não ser que a própria dock tenha pedido visibilidade nesse meio-tempo. O módulo `docking.js` vem da própria Ubuntu Dock (mesma URI, mesma instância).

- `DOCK_PEEK_MS=0` remove a extensão.
- O `metadata.json` declara só a versão major atual do GNOME. Depois de um upgrade do GNOME, rode o script de novo.
