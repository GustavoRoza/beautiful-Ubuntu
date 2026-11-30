# Extensões do GNOME Shell

| UUID | Origem | Função |
|---|---|---|
| `blur-my-shell@aunetx` | extensions.gnome.org, **versão fixa** (v78, SHA-256 conferido) | vidro na barra, dock, menus, visão geral e terminal |
| `dock-peek@setup-ubuntu` | gerada pelo script | mostra a dock por `$DOCK_PEEK_MS` ms ao trocar de área |
| `ubuntu-dock@ubuntu.com`, `tiling-assistant@ubuntu.com` | pacote `gnome-shell-ubuntu-extensions` | são do Ubuntu e ligadas pelo modo de sessão; o script só configura, não instala |
| `tilingshell@ferrarodomenico.com` | *aposentada* | instalada por versões anteriores; o script a remove (ver abaixo) |
| `clipboard-indicator@tudmotu.com` | *retirada por segurança* | instalada por versões anteriores; o script avisa e o `remover-dependencias.sh` a remove (ver [seguranca.md](seguranca.md)) |

As listas ficam em constantes no topo do script: `EXTENSIONS` (da loja, hoje só o Blur my Shell), `RETIRED_EXTENSIONS` (o script remove) e `LEGACY_EXTENSIONS` (o script só avisa). A versão fixada fica em `EXT_BLUR_VERSION`, `EXT_BLUR_TAG` e `EXT_BLUR_SHA256`.

Extensão de terceiros roda dentro do compositor, com acesso a teclado, tela e área de transferência. Por isso só entra uma, e sob controle. O porquê e o procedimento para atualizar a versão estão em [seguranca.md](seguranca.md).

## Instalação (`install_blur` e `ego_install`)

Um trecho em Python baixa o Blur my Shell sem depender do `gext`:

1. `GET https://extensions.gnome.org/download-extension/blur-my-shell@aunetx.shell-extension.zip?version_tag=$EXT_BLUR_TAG`: o `version_tag` fixado, e não "a versão mais nova para este GNOME". Tenta 3 vezes em erro de rede ou HTTP 5xx; um 404 quer dizer que a versão fixada saiu do ar. O download tem limite de 8 MB;
2. confere o SHA-256 do zip com `EXT_BLUR_SHA256` **antes de abri-lo**. Se for diferente, nada é instalado e o que já estava lá fica;
3. recusa zips com caminhos que saiam da pasta de destino (zip slip) e um `metadata.json` sem o UUID esperado;
4. tira `unlock-dialog` de `session-modes` no `metadata.json`: assim o Shell desliga a extensão ao bloquear a sessão, e o código dela não roda no diálogo de desbloqueio;
5. grava o hash conferido em `.setup-ubuntu-sha256`, dentro da pasta da extensão;
6. extrai para `<uuid>.tmp` e renomeia de uma vez para `~/.local/share/gnome-shell/extensions/<uuid>`.

A cada execução, `install_blur`:
- apaga `~/.local/share/gnome-shell/extension-updates/blur-my-shell@aunetx`, se existir: é uma atualização que o Shell baixou e aplicaria no próximo login, por cima da versão fixada;
- não baixa nada se o `.setup-ubuntu-sha256` bater com o `EXT_BLUR_SHA256`. Se não bater (instalação de uma versão anterior do script, atualização feita pelo Shell, troca à mão), reinstala a versão fixada;
- compila os schemas, se for preciso, e avisa se o `metadata.json` não declarar o GNOME atual;
- avisa se o app Extensões (`org.gnome.Extensions.desktop`) ou o Extension Manager (`com.mattjakeman.ExtensionManager.desktop`) estiver instalado. Com um deles, o Shell atualiza as extensões do usuário sozinho, a cada 24 h, e troca a versão fixada pela mais nova no próximo login.

Depois ativa tudo:
- `org.gnome.shell enabled-extensions` += extensões ok;
- `org.gnome.shell disabled-extensions` -= extensões ok;
- `org.gnome.shell disable-user-extensions` = `false`.

Extensões recém-baixadas só carregam depois de logout/login (no Wayland não dá para reiniciar o Shell).

## Extensões aposentadas (`remove_retired_extensions`)

Uma extensão de `RETIRED_EXTENSIONS` só é removida se **não** existia antes do primeiro backup (`~/setup-ubuntu-backup/original/extensions-before.txt`). Ao remover, o script tira o UUID de `enabled-extensions`, apaga a pasta e limpa o dconf dela.

Caso atual: o Tiling Shell saiu e o **Tiling Assistant do Ubuntu** volta a ser ativado (Super+setas, arrastar janelas para as bordas). A exceção é quando ele já estava desligado no backup original.

As de `LEGACY_EXTENSIONS` (o Clipboard Indicator) não são removidas pelo `setup-ubuntu.sh`: ele só avisa, no `preflight`, e o `--restore` as apaga como as outras do script. Quem remove é o [`remover-dependencias.sh`](../remover-dependencias.sh), porque a remoção também envolve pacotes e um histórico com dados do usuário (ver [seguranca.md](seguranca.md#computadores-que-rodaram-uma-versão-antiga)).

## Blur my Shell

### Pipelines

O script cria três pipelines próprios e não mexe nos que você tiver criado:

| ID | Nome | Efeitos | Usado em |
|---|---|---|---|
| `pipeline_setup_glass_dock` | Liquid Glass claro | `luminosity` (sat. 1.15) → `refraction` (blur `$GLASS_BLUR`, véu branco 0.12 ou `$GLASS_TINT` a 0.25; com paleta, o tom é a primária da variante escura, nos dois modos; na `neutro`, grafite no escuro e branco no claro) → `noise` | barra de cima, dock, pastas de apps |
| `pipeline_setup_glass_popup` | Liquid Glass escuro / Vidro claro dos menus | `luminosity` (1.2) → `refraction` (blur 18; véu escuro a 0.38 no modo escuro, claro a 0.55 no modo claro; com paleta, o véu é o fundo dela) → `noise` | menus, Configurações rápidas, calendário, notificações, Alt+Tab, OSDs, diálogos |
| `pipeline_setup_glass` | Vidro fosco | `dual_kawase_blur` (raio 40, brilho 0.85) → `color` (só com paleta: o fundo dela a 0.10) → `luminosity` (1.2) → `noise` | visão geral, captura de tela, terminal |

O véu dos menus segue o modo aplicado pelo script, porque o texto do GNOME Shell é branco no modo escuro e escuro no claro. Se o modo for trocado depois pelo GNOME, rode o script de novo: sem `--escuro`/`--claro` ele usa o modo atual.

A v78 fixada tem todos os efeitos, inclusive o `refraction`. As reservas abaixo continuam no código para o caso de uma troca de pin para outra versão:
- **sem o efeito `refraction`:** a dock e o painel usam `dual_kawase_blur` (raio `GLASS_BLUR×2`) + `color`, e os popups usam `dual_kawase_blur` com brilho 0.6 no modo escuro (mais um `color` com o fundo da paleta a 0.25, se houver) ou brilho 1.0 com um `color` claro a 0.55 no modo claro;
- **sem os efeitos básicos** (`dual_kawase_blur luminosity color noise`, presentes a partir da v76): tudo usa `pipeline_default`, e o resumo fala em "blur padrão do Blur my Shell" em vez de Liquid Glass. O mesmo acontece se a criação dos pipelines falhar.

Para saber quais efeitos existem, `blur_has` procura as definições nos `.js` da extensão instalada.

### Ajustes por componente

- `panel`, `dash-to-dock`, `popup`: `static-blur false` (o blur dinâmico desfoca também as janelas que passam por baixo) e `override-background true`. Na dock, `style-dash-to-dock 0`.
- `popup`: liga `blur-<x>` para menus, submenus, quick-settings, calendar, notifications, switchers, osds, dialogs, behind-dialogs, screenshot, resize-popups, candidates e keyboard, **se a chave existir** na versão instalada (`bms_set`).
- `applications` (com `TERMINAL_BLUR=1`): blur só para o Ptyxis (`enable-all false` + whitelist com o WM_CLASS `org.gnome.Ptyxis`), `opacity 255` para o texto ficar 100% opaco, sem opacidade dinâmica nem blur na visão geral.
- `lockscreen`: `blur false`. A extensão nem roda na tela de bloqueio (o `unlock-dialog` sai do `metadata.json` na instalação), e o GNOME já desfoca o papel de parede ali.

## dock-peek (extensão local)

É gerada em `~/.local/share/gnome-shell/extensions/dock-peek@setup-ubuntu/`, com `metadata.json` e `extension.js` escritos por `write_managed`.

Como funciona: ela escuta `active-workspace-changed` e, fora da visão geral, liga `requiresVisibility` nas dashes de todas as docks. É o mesmo pedido que a Ubuntu Dock usa para um app urgente, então a dock aparece mesmo com uma janela por cima. Depois de `PEEK_MS` ela solta o pedido, a não ser que a própria dock tenha pedido visibilidade nesse meio-tempo. O módulo `docking.js` vem da própria Ubuntu Dock (mesma URI, mesma instância).

- `DOCK_PEEK_MS=0` remove a extensão.
- O `metadata.json` declara só a versão major atual do GNOME. Depois de um upgrade do GNOME, rode o script de novo.
