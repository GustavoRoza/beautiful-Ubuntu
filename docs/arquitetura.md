# Arquitetura do script

`setup-ubuntu.sh` é um arquivo Bash único (`set -Eeuo pipefail`), dividido em seções com cabeçalhos `# --- N. Nome ---`:

| Seção | Conteúdo |
|---|---|
| Cabeçalho (linhas 2–12) | uso; **é o texto do `--help`** (`usage()` imprime as linhas 2–12) |
| Comentário de contexto | o que mudou no Ubuntu 26.04/GNOME 50 e foi levado em conta |
| `Opções` | variáveis de ambiente com padrão (ver [configuracao.md](configuracao.md)) |
| Constantes | caminhos XDG (incluindo `PALETA_ESTADO`, a paleta lembrada), UUIDs, `PACKAGES`, `DCONF_PATHS`, marcadores de bloco, IDs de pipeline |
| Paletas | bloco gerado por `tools/extrair-paletas.py` entre `# >>> paletas` e `# <<< paletas <<<`: `PALETAS` e `paleta_dados NOME escuro\|claro`, que define as `P_*` |
| `Saída` | cores, `step/info/ok/warn/die`, `trap ERR` |
| `Utilitários` | funções de gsettings, arquivos e backup (abaixo) |
| `1.` … `11.` | uma função por etapa (ver [etapas.md](etapas.md)) |
| `Resumo`, `Restauração` | `summary`, `restore`, `restore_file` |
| `main` | trata os argumentos e chama as etapas em ordem |

## Estado global

| Variável | Preenchida em | Usada em |
|---|---|---|
| `APPLIED[]` | cada etapa | linhas do resumo |
| `WARNINGS[]` | `warn` | avisos no fim do resumo |
| `NEED_RELOGIN[]` | extensões novas, volta do shell de login | "Exigem logout/login" |
| `OK_EXTS[]` | `install_extensions` | lista a ativar |
| `INSTALLED_PKGS[]` | `install_packages` | `packages-installed.txt` |
| `SHELL_VERSION`, `SHELL_MAJOR` | `preflight` | download de extensões, metadata do dock-peek |
| `BEFORE_SHELL`, `BEFORE_PKGS[]`, `BEFORE_EXTS[]` | `preflight` | backup |
| `TERM_CHOICE` | `install_packages` | terminal, blur, xdg-terminals |
| `PALETA`, `SEM_PALETA`, `MODO_PEDIDO` | `main` (`--paleta`, `--sem-paleta`, `--escuro`/`--claro`); `recall_palette` preenche `PALETA` com a lembrada | quase todas as etapas: sem paleta, nada de cores |
| `PALETA_ORIGEM` | `recall_palette`: `pedida`, `lembrada` ou vazia | o que é do sistema (destaque, papel de parede) só com `pedida` |
| `P_*` (`P_WALLPAPER_ESCURO`, `P_WALLPAPER_CLARO`, `P_ACCENT`, `P_VIDRO`, `P_ANSI[]`…) | `paleta_dados`, chamada por `resolve_colors` | `resolve_colors`, `apply_wallpaper`, `list_palettes` |
| `MODO` | `preflight` (o pedido ou o atual do sistema) | tema GTK, terminal, prompt, véu dos menus |
| `PAL_BG`, `PAL_FG`, `PAL_CURSOR`, `PAL_SEL`, `PALETTE[]`, `GLASS_VEIL` | `resolve_colors` | temas do Ghostty e do Ptyxis, pipelines do vidro |
| `BACKUP_DIR` | `make_backup` | `track_file` |

## Funções utilitárias

| Função | O que faz |
|---|---|
| `gset [--schemadir DIR] SCHEMA KEY VALOR` | grava só se a chave existir e for gravável; caso contrário avisa e retorna 0 |
| `greset SCHEMA KEY` | volta a chave ao padrão, pulando (em silêncio) as que não existem |
| `xset UUID SCHEMA KEY VALOR` | `gset` com os schemas de uma extensão (local ou do sistema) |
| `ext_schemadir UUID` | acha a pasta com `gschemas.compiled` da extensão |
| `strv [--schemadir DIR] SCHEMA KEY add\|remove ITEM…` | edita listas de strings sem duplicar itens (Python + Gio) |
| `bms_set COMPONENTE KEY VALOR` | `xset` no Blur my Shell só se a chave existir na versão instalada |
| `blur_has EFEITO…` | verifica se o Blur my Shell instalado tem esses efeitos |
| `write_managed DEST < conteúdo` | **arquivo inteiro** gerado pelo script: segue symlinks, só grava se mudou, registra no backup |
| `upsert_block ARQ < conteúdo` | **bloco gerenciado** no fim do arquivo; o resto é preservado |
| `remove_managed ARQ` | apaga um arquivo do script, registrando-o antes no backup |
| `install_if_changed TMP DEST MODO` | base das duas anteriores (`cmp`, `track_file`, `install -m 0644`) |
| `track_file file\|block PATH` | grava o estado anterior no `files.tsv`, uma vez por execução |
| `pkg_installed`, `apt_has_candidate` | consultas ao dpkg/apt (com `LC_ALL=C`) |
| `yaru_variant`, `terminal_desktop`, `terminal_wm_class` | mapeamentos |
| `current_mode` | `escuro` só com `color-scheme 'prefer-dark'`, como o app Configurações |
| `recall_palette`, `remember_palette` | leem e gravam a paleta lembrada (`~/.config/setup-ubuntu/paleta`) |
| `resolve_colors` | preenche `GLASS_TINT` e `PROMPT_*` com a paleta (e `ACCENT`, só com `--paleta`), só onde vieram vazios do ambiente |
| `list_palettes` | `--listar-paletas`, com amostras em cor 24 bits num terminal e a paleta lembrada |

Três trechos em Python embutidos (heredoc `<<'PY'`, rodados com `"$SETUP_PYTHON" -I -`): `strv`, `ego_install` e `blur_pipeline`. O Python entra onde o `gsettings` da linha de comando é ruim: listas sem duplicar, variants aninhados (`a{sa{sv}}`) e download e extração seguros. Fora deles há só um `python3 -c` de uma linha, em `apply_wallpaper`, para montar as URIs `file://` dos papéis de parede.

## Princípios

- **Idempotente:** rodar de novo não duplica nada. Arquivos iguais aparecem como "(sem mudanças)", listas não repetem itens e blocos são substituídos.
- **Tolerante a versões:** a chave não existe? Avisa e segue. O efeito do Blur my Shell não existe? Usa uma reserva. O GNOME é diferente do esperado? Avisa.
- **Não destrutivo:** faz backup antes de mudar, edita só dentro do próprio bloco nos dotfiles e só remove o que o próprio script instalou.
- **Privilégio mínimo:** nunca roda como root, e o `sudo` aparece só para `apt-get`, `add-apt-repository` e `chsh` (este último só para desfazer o zsh de versões anteriores, na execução normal ou no `--restore`).
- **Só repositórios oficiais:** APT do Ubuntu (main + universe) e extensions.gnome.org. Nada de PPA nem `curl | sh`.

## Armadilhas

- **`TOTAL_STEPS=12` é fixo.** Quem adiciona ou remove uma etapa precisa atualizar esse número.
- **O `--help` são as linhas 2–12 do arquivo.** Mexer no cabeçalho muda a ajuda; uma linha a mais ou a menos exige mudar o intervalo em `usage()`.
- **O bloco de paletas é gerado.** Não edite à mão: rode `tools/extrair-paletas.py --atualizar`, que reescreve só o que está entre os marcadores.
- **Cor só com paleta.** Código novo que grave cor precisa ficar atrás de uma variável de ambiente explícita ou de uma destas condições:
  - `[[ -n $PALETA ]]` para o que o script **regenera a cada execução** (temas do terminal, prompt, pipelines do vidro): vale também com a paleta lembrada;
  - `[[ $PALETA_ORIGEM == pedida ]]` para **configurações do sistema** que o usuário pode mudar depois (destaque, papel de parede): só com `--paleta` explícito.
  Para desfazer algo com `--sem-paleta`, teste `(( SEM_PALETA ))` e só reverta o que for claramente do script (como uma paleta `setup-*`).
- **`DCONF_PATHS`:** uma chave gravada fora desses caminhos não é desfeita pelo `--restore`.
- **Ordem:** toda etapa que altera configuração precisa vir **depois** de `make_backup`. Antes dele só ficam o `preflight` e a instalação de pacotes.
- **`pipefail` + SIGPIPE:** `cmd | grep -q` pode falhar à toa, porque o `grep` fecha o pipe e o `cmd` morre. Use `fc-list -q` e um `awk` sem `exit`, como o script já faz.
- **Locale:** a saída do `apt-cache` é traduzida ("Candidato:"), por isso ele roda com `LC_ALL=C LANGUAGE=''`.
- **`set -e`:** os utilitários avisam e retornam 0 em falhas que não são graves, para uma chave ausente não derrubar o script inteiro. Mantenha esse padrão.
- **`write_managed` sobrescreve o arquivo inteiro** (`config.ghostty`, `starship.toml`…). O que o usuário editou à mão nesses arquivos se perde na próxima execução, embora fique no backup.
- **O bloco gerenciado sempre vai para o fim do arquivo.** Isso é proposital: no `~/.bashrc`, o Starship precisa ser o último a definir o prompt.
- **dock-peek** declara só o `SHELL_MAJOR` atual. Depois de um upgrade do GNOME, o script precisa rodar de novo.

## Como adicionar uma etapa

1. Crie `apply_<algo>()` começando com `step "Descrição"`, na seção numerada certa.
2. Chame a função em `main()`, depois de `make_backup`, e atualize `TOTAL_STEPS`.
3. Grave configurações só com `gset`, `xset` ou `strv`, nunca com `gsettings set` direto.
4. Confira se o caminho do schema está em `DCONF_PATHS`; se não estiver, acrescente.
5. Para arquivos, use `write_managed` (o arquivo é todo do script) ou `upsert_block` (o arquivo é do usuário).
6. Pacotes novos vão em `PACKAGES`, só do APT oficial. Extensões da loja vão em `EXTENSIONS`; para aposentar uma, mova-a para `RETIRED_EXTENSIONS`.
7. Opções novas: declare em `Opções`, valide no `preflight` e documente em [configuracao.md](configuracao.md).
8. Registre o resultado com `APPLIED+=(…)`, e com `NEED_RELOGIN+=(…)` se depender de logout.
9. Atualize [etapas.md](etapas.md), [roadmap.md](roadmap.md) e, se houver uma escolha não óbvia, [decisoes.md](decisoes.md).

## Como testar

- `bash -n setup-ubuntu.sh` (sintaxe) e `shellcheck -s bash -S style setup-ubuntu.sh` (`sudo apt install shellcheck`).
- O ideal é rodar numa **VM com Ubuntu 26.04**: o script altera a sessão de verdade e usa `sudo` (pacotes e, para quem usou uma versão antiga, a volta do shell de login).
- Rode **duas vezes**. Na segunda, os arquivos devem aparecer como "(sem mudanças)" e nenhum aviso novo deve surgir.
- Teste `--restore` e confira se dconf, dotfiles, extensões e shell voltaram ao que eram.
- Teste as variações que mudam o caminho do código: sem paleta nenhuma, `--paleta NOME` com `--escuro` e com `--claro` (inclusive a `neutro`, que grava um wallpaper diferente em cada chave; troque o modo pelas Configurações rápidas e veja o papel de parede acompanhar), sem `--paleta` depois de uma execução com paleta (terminal, prompt e vidro mantêm a cor; destaque e papel de parede não são regravados), `--sem-paleta`, `--escuro`/`--claro` sem paleta, `TERMINAL_APP=ptyxis`, `DOCK_PEEK_MS=0`, `TERMINAL_BLUR=0`, `USE_LOCATION=0`, `GLASS_TINT=#rrggbb`.
- Paletas: `tools/extrair-paletas.py` mostra a tabela de contraste de cada variante e `--previa ARQ.html` gera uma prévia com o prompt simulado.
