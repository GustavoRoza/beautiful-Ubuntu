# Etapas do script

Cada etapa é uma função chamada por `main()`, nesta ordem. As escritas no gsettings passam por `gset`/`xset`/`strv` (ver [arquitetura.md](arquitetura.md)): se a chave não existe na versão instalada, o script avisa e segue em frente.

**Cor só com paleta.** Há três situações:

| Situação | Destaque, tema GTK, papel de parede | Terminal, prompt e vidro (gerados a cada execução) |
|---|---|---|
| `--paleta NOME` | recebem a paleta | recebem a paleta |
| sem `--paleta`, com uma paleta lembrada | ficam como estão | continuam com a paleta lembrada, na variante do modo |
| sem paleta nenhuma (primeira vez, ou depois de `--sem-paleta`) | ficam como estão | saem sem cor: tema padrão do terminal, prompt do Ubuntu, vidro sem tom |

A paleta lembrada fica em `~/.config/setup-ubuntu/paleta` (ver [configuracao.md](configuracao.md#a-paleta-lembrada)). Os efeitos de vidro e o resto valem nos três casos. `--escuro` e `--claro` trocam o modo do sistema, com ou sem paleta.

## Paletas

Cada wallpaper de `wlppr/` tem uma paleta, calculada por [`tools/extrair-paletas.py`](../tools/extrair-paletas.py) e gravada no script entre os marcadores `# >>> paletas` e `# <<< paletas <<<` (função `paleta_dados NOME escuro|claro`). O script não calcula cor nenhuma: só lê os valores prontos. Um par `NOME_escuro` + `NOME_claro` dá uma paleta só, com um wallpaper para cada modo (`P_WALLPAPER_ESCURO` e `P_WALLPAPER_CLARO`; numa paleta de um wallpaper só, os dois são o mesmo arquivo).

| Papel | Onde aparece |
|---|---|
| fundo | fundo do terminal, véu dos menus e véu de 10% do vidro fosco |
| superfície | só na amostra do `--listar-paletas` (era a seleção no Ghostty; o Ptyxis não tem cor de seleção na paleta) |
| primária | `$` do prompt e cursor. A primária da variante escura também dá, nos dois modos, o tom do vidro da barra de cima, da dock e das pastas (`GLASS_TINT`; na `neutro`, grafite no escuro e branco no claro) e, pela matiz, a cor de destaque do GNOME |
| secundária | `usuário@máquina` |
| acento | branch do git |
| pasta e texto | derivadas: a primária mais clara (mais escura no modo claro) e a matiz do fundo quase branca (quase preta no modo claro) |

As 16 cores ANSI também são derivadas: a primária, a secundária e o acento ocupam o lugar da cor ANSI de matiz parecida, e as outras ficam com o tom de referência. O vermelho e o verde só aceitam cores numa faixa estreita de matiz, para continuarem reconhecíveis como erro e sucesso. Cada variante (escura e clara) passa pelo contraste mínimo de 4,5:1 para texto e 3:1 para o prompt em negrito; o que não passa é clareado (ou escurecido) em OKLCH, mantendo a matiz. Para ver as paletas: `./setup-ubuntu.sh --listar-paletas` ou `tools/extrair-paletas.py --previa previa.html`.

A `neutro` sai de wallpapers sem cor, e os papéis vêm da luminosidade, todos em cinza. No modo escuro, a primária é quase branca, a pasta e o texto são cinzas bem claros, e a secundária e o acento, cinzas médios. No claro, a mesma escala ao contrário, sobre o fundo do wallpaper branco. As cores ANSI 1–6 ficam com os tons de referência (erro em vermelho, diff em verde), e o destaque é `slate`, porque a primária não tem matiz.

## 1. Verificando o ambiente — `preflight`

**Aborta** se:
- está rodando como root;
- não há sessão D-Bus ou a sessão não é GNOME;
- falta algum destes comandos: `gnome-shell gsettings apt-get apt-cache dpkg-query getent fc-list`;
- alguma opção tem um valor inválido (todas são conferidas, a maioria em `validate_options`; ver [configuracao.md](configuracao.md#validação)).

Antes dele, ainda em `main`, o script para se a paleta pedida não existe (e lista as disponíveis) ou se `--escuro` e `--claro`, ou `--paleta` e `--sem-paleta`, vieram juntos. Nada foi alterado até aí.

**Só avisa e continua** se a distro não for Ubuntu, a versão não for 26.04, a sessão não for Wayland, os nomes antigos `CYAN*` forem usados, `TERMINAL_APP` ou `CLIPBOARD_KEY` vierem no ambiente (não existem mais), a paleta lembrada não existir mais ou, havendo um destaque a aplicar, o GNOME for anterior ao 47 (sem `accent-color` nativo). Também avisa se uma versão anterior do script deixou instalado algo que saiu por segurança (Clipboard Indicator, app Extensões, Starship, Ghostty) e aponta o `remover-dependencias.sh` (ver [seguranca.md](seguranca.md)).

Também lê a paleta lembrada, se não veio `--paleta` nem `--sem-paleta` (`recall_palette`, que define `PALETA_ORIGEM`), define o modo (`MODO`: o de `--escuro`/`--claro` ou, sem eles, o atual do sistema), resolve as cores da paleta (`resolve_colors`: ela preenche só as opções que vieram vazias do ambiente, e o `ACCENT` só com `--paleta`), lê a versão do GNOME Shell (`SHELL_VERSION`, `SHELL_MAJOR`) e guarda o estado anterior para o backup: shell de login, pacotes já instalados e extensões presentes em `~/.local/share/gnome-shell/extensions`.

## 2. Pacotes do sistema — `install_packages`

Instala só o que falta, e só aí chama o `sudo`, com `--no-install-recommends`. Habilita o componente `universe` se ele não estiver ativo e faltar uma das fontes (as únicas que vêm dele).

| Pacote | Para quê |
|---|---|
| `fonts-inter`, `fonts-hack` | fontes da interface e monoespaçada (universe) |
| `python3-gi` | trechos em Python (Gio) embutidos no script |
| `dconf-cli` | backup e restauração |
| `libglib2.0-bin` | `gsettings` e `glib-compile-schemas` (já vem no desktop, e o `preflight` exige o `gsettings`; está na lista por garantia) |

Pacotes que não estão disponíveis geram um aviso e ficam de fora. Se nenhum for encontrado, o script para, porque o APT provavelmente está com problema. O Starship, o Ghostty e o app Extensões (`gnome-shell-extension-prefs`) saíram da lista por segurança (ver [seguranca.md](seguranca.md)).

## 3. Backup — `make_backup`

Grava em `~/setup-ubuntu-backup/<data-hora>/` um dump completo do dconf, os caminhos do dconf que o script altera, o shell de login e as listas de pacotes e extensões. Os arquivos são registrados depois, à medida que vão sendo alterados. Detalhes em [backup-e-restauracao.md](backup-e-restauracao.md).

## 4. Aparência — `apply_appearance`

Primeiro grava a paleta usada em `~/.config/setup-ubuntu/paleta` (`remember_palette`), para a próxima execução continuar com ela. Sem paleta, apaga esse arquivo, se existir.

| Chave (`org.gnome.desktop.interface`, salvo indicação) | Valor | Quando |
|---|---|---|
| `color-scheme` | `'prefer-dark'` (`--escuro`) ou `'default'` (`--claro`), como o app Configurações | só com `--escuro` ou `--claro` |
| `accent-color` | `$ACCENT` (o da paleta, se a variável vier vazia) | com `--paleta` ou `ACCENT` (a paleta lembrada não muda o destaque) |
| `gtk-theme` | `Yaru-<variante>`, com `-dark` no modo escuro (só se o tema existir) | com destaque; ou, sem destaque mas com `--escuro`/`--claro`, a variante do tema Yaru atual |
| `icon-theme` | o mesmo, **só se** o tema de ícones atual for Yaru* (um tema próprio é mantido) | junto com o `gtk-theme` |
| `org.gnome.desktop.background picture-uri` e `picture-uri-dark` | o wallpaper da paleta, copiado de `wlppr/` para `~/.local/share/backgrounds/`. Na `neutro`, o claro vai em `picture-uri` e o escuro em `picture-uri-dark`, e o GNOME mostra o do modo; nas outras, o mesmo arquivo nas duas | só com `--paleta` (a paleta lembrada não muda o papel de parede) |
| `font-name`, `document-font-name` | `$UI_FONT` (só se o fontconfig achar a família) |
| `org.gnome.desktop.wm.preferences titlebar-font` | `<família> Bold <tamanho>` |
| `monospace-font-name` | `$MONO_FONT` (só se o fontconfig achar a família) |

Mapeamento do destaque para a variante Yaru (o mesmo que o libadwaita do Ubuntu usa):

| `ACCENT` | blue | teal | green | yellow | orange | red | pink | purple | slate | brown |
|---|---|---|---|---|---|---|---|---|---|---|
| Yaru | blue | prussiangreen | olive | yellow | *(padrão)* | red | magenta | purple | sage | wartybrown |

## 5. Luz noturna — `apply_night_light`

`org.gnome.settings-daemon.plugins.color`: ligada, horário automático, temperatura `$NIGHT_LIGHT_TEMP` K, com 18:30–06:30 como reserva para quando não há localização.
Com `USE_LOCATION=1`, liga `org.gnome.system.location` com precisão de cidade, que é o que permite calcular o pôr do sol.

## 6. Áreas de trabalho, gestos e Alt+Tab — `apply_workspaces`

| Chave | Valor |
|---|---|
| `org.gnome.mutter dynamic-workspaces` | `true` |
| `org.gnome.desktop.peripherals.touchpad send-events` | `'enabled'` (os gestos de 3 dedos são nativos) |
| `org.gnome.shell.window-switcher current-workspace-only` | `true` (Alt+Tab) |
| `org.gnome.shell.app-switcher current-workspace-only` | `true` (Super+Tab) |

## 7. Ubuntu Dock — `apply_dock`

Schema `org.gnome.shell.extensions.dash-to-dock`. A etapa é pulada se ele não existir.

| Chave | Valor | Efeito |
|---|---|---|
| `dock-position` | `'BOTTOM'` | embaixo |
| `extend-height` | `false` | flutuante e centralizada, sem "modo painel" |
| `dash-max-icon-size` | `$DOCK_ICON_SIZE` | tamanho máximo dos ícones |
| `dock-fixed` / `autohide` / `intellihide` | `false` / `true` / `true` | auto-ocultar |
| `intellihide-mode` | `'ALL_WINDOWS'` | esconde quando qualquer janela encosta nela |
| `transparency-mode` / `custom-background-color` | `'DEFAULT'` / `false` | o fundo fica por conta do Blur my Shell |
| `isolate-workspaces` | `true` | só os apps da área atual |
| `icon-size-fixed` / `scroll-action` | `false` / `'switch-workspace'` | rolar o mouse em qualquer ponto da dock, ícones inclusive, troca de área (para cima: a anterior; para baixo: a seguinte). Não vale na visão geral, e há 250 ms entre uma troca e outra, para o touchpad não pular várias áreas. Com `icon-size-fixed false`, os ícones ficam em `$DOCK_ICON_SIZE` e só diminuem se não couberem na largura da tela, em vez de virar uma lista que rola |

## 8. Extensões — `install_extensions`

Remove extensões aposentadas, instala o Blur my Shell do extensions.gnome.org na **versão fixada** (SHA-256 conferido, fora da tela de bloqueio; reinstala se a instalada for outra e descarta uma atualização que o Shell tenha deixado pendente), gera a extensão local `dock-peek@setup-ubuntu` e ativa as duas. Avisa se o app Extensões ou o Extension Manager estiverem instalados, porque com eles o Shell troca a versão fixada pela mais nova. Ver [extensoes.md](extensoes.md).

## 9. Configuração das extensões — `configure_extensions`

Configura o Blur my Shell (pipelines de vidro e onde cada um é aplicado), se os schemas compilados dele estiverem disponíveis. O componente da tela de bloqueio fica desligado. Ver [extensoes.md](extensoes.md).

## 10. Terminal — `configure_terminal`

O terminal é o Ptyxis, o padrão do Ubuntu 26.04 (e do Ctrl+Alt+T, pelo `xdg-terminal-exec`). Com paleta (pedida ou lembrada), ele recebe a variante do modo (`MODO`): fundo, texto, cursor (primária) e as 16 cores ANSI. Sem paleta, fica com as cores dele e só ganha fonte, fundo translúcido e blur. Com paleta, o terminal fica no modo do script: se o modo for trocado depois pelo GNOME, ele não acompanha até a próxima execução (veja [decisoes.md](decisoes.md)).

- `~/.local/share/org.gnome.Ptyxis/palettes/setup-<paleta>.palette` (só com paleta);
- `org.gnome.Ptyxis`: `use-system-font true`; com paleta, `interface-style` `'dark'` ou `'light'` (sem paleta ele não é preso a um modo). Se o Ptyxis nunca foi aberto, cria o perfil padrão; nele grava `opacity $TERMINAL_OPACITY` e, com paleta, `palette 'setup-<paleta>'`;
- com `--sem-paleta`: `interface-style` volta ao padrão (seguir o sistema) e a `palette` do perfil também, se for uma `setup-*` (uma paleta escolhida por você fica);
- o Ptyxis é adicionado aos favoritos da dock (`org.gnome.shell favorite-apps`).

## 11. Prompt do Bash — `configure_shell`

O shell de login **não é alterado**: continua o Bash de sempre, só que com outro visual.

O `~/.bashrc` recebe um **bloco gerenciado** entre `# >>> setup-ubuntu >>>` e `# <<< setup-ubuntu <<<`, e o resto do arquivo fica como estava (inclusive a permissão dele). O bloco só age em shells interativos e:
- liga as completions coloridas do readline: `colored-stats` usa as cores do `ls` e `colored-completion-prefix` destaca o trecho já digitado;
- **só com paleta** (pedida ou lembrada), define o prompt `usuário@máquina:~/pasta (branch)$` no formato do Ubuntu, sem ícones e **só com o Bash**: um `PS1` com as cores `PROMPT_USER_COLOR` (secundária), `PROMPT_DIR_COLOR` (pasta), `PROMPT_BRANCH_COLOR` (acento) e `PROMPT_COLOR` (primária, no `$`), tiradas da variante do modo, e o título da janela como no Ubuntu (`usuário@máquina: pasta`).

O branch vem da função `__setup_ubuntu_branch`, que o bloco acrescenta ao `PROMPT_COMMAND` (depois do que já estiver lá, como o do `vte.sh`). Ela lê o `.git/HEAD` subindo as pastas, segue o arquivo `.git` de worktrees e submódulos, não roda o `git` nem nada dentro do repositório e limpa o nome antes de mostrá-lo. Detalhes em [seguranca.md](seguranca.md#starship).

Sem paleta, o Bash fica com o prompt do Ubuntu. Como a paleta fica lembrada, uma execução sem `--paleta` mantém o prompt colorido; só o `--sem-paleta` o tira do bloco. O prompt vale nos terminais abertos depois da execução, sem precisar de logout.

**Migração de versões anteriores** (`retire_zsh`): as versões antigas trocavam o shell de login para o zsh. Se o shell atual é o zsh e o do primeiro backup não era, o script volta para o shell do backup (`sudo chsh`). Ele também tira os blocos do setup-ubuntu de `~/.zshenv`, `~/.zprofile` e `~/.zshrc`, e apaga os arquivos que não existiam antes e ficaram vazios. Se o zsh já era o shell antes do script, nada disso é feito. Os pacotes do zsh não são desinstalados.

## 12. Resumo — `summary`

Lista o que foi aplicado (`APPLIED`), onde ficou o backup, como desfazer, o que já vale na hora, o que ficou preso ao modo atual (o vidro dos menus e, com paleta, o terminal e o prompt) e o que pede logout/login (`NEED_RELOGIN`), e repete todos os avisos (`WARNINGS`).
