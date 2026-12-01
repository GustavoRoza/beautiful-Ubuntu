# Arquitetura do script

`setup-ubuntu.sh` é um arquivo Bash único (`set -Eeuo pipefail`), dividido em seções com cabeçalhos `# --- N. Nome ---`:

| Seção | Conteúdo |
|---|---|
| Cabeçalho (linhas 2–12) | uso; **é o texto do `--help`** (`usage()` imprime as linhas 2–12) |
| Comentário de contexto | o que mudou no Ubuntu 26.04/GNOME 50 e foi levado em conta |
| `Opções` | variáveis de ambiente com padrão (ver [configuracao.md](configuracao.md)) |
| Constantes | caminhos XDG (incluindo `PALETA_ESTADO`, a paleta lembrada), UUIDs e a versão fixada do Blur my Shell (`EXT_BLUR_*`), `PACKAGES`, `LEGACY_*`, `UPDATER_APPS`, `DCONF_PATHS`, marcadores de bloco, IDs de pipeline |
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
| `PALETA`, `SEM_PALETA`, `MODO_PEDIDO` | `main` (`--paleta`, `--sem-paleta`, `--escuro`/`--claro`); `recall_palette` preenche `PALETA` com a lembrada | quase todas as etapas: sem paleta, nada de cores |
| `PALETA_ORIGEM` | `recall_palette`: `pedida`, `lembrada` ou vazia | o que é do sistema (destaque, papel de parede) só com `pedida` |
| `P_*` (`P_WALLPAPER_ESCURO`, `P_WALLPAPER_CLARO`, `P_ACCENT`, `P_VIDRO`, `P_ANSI[]`…) | `paleta_dados`, chamada por `resolve_colors` | `resolve_colors`, `apply_wallpaper`, `list_palettes` |
| `MODO` | `preflight` (o pedido ou o atual do sistema) | tema GTK, terminal, prompt, véu dos menus |
| `PAL_BG`, `PAL_FG`, `PAL_CURSOR`, `PALETTE[]`, `GLASS_VEIL` | `resolve_colors` | paleta do Ptyxis, pipelines do vidro |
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
| `install_if_changed TMP DEST MODO` | base das duas anteriores (`cmp`, `track_file`, `install`; um arquivo que já existe mantém a permissão dele, um novo sai com 0644) |
| `track_file file\|block PATH` | grava o estado anterior no `files.tsv`, uma vez por execução |
| `pkg_installed`, `apt_has_candidate` | consultas ao dpkg/apt (com `LC_ALL=C`) |
| `yaru_variant` | mapeamento do destaque para a variante Yaru |
| `valid_shell CAMINHO` | o caminho é um shell de `/etc/shells`? (antes de todo `sudo chsh`) |
| `updater_apps` | lista os apps instalados que fazem o Shell atualizar extensões sozinho (`UPDATER_APPS`) |
| `legacy_leftovers` | avisa do que versões anteriores instalaram e saiu por segurança (`LEGACY_EXTENSIONS`, `LEGACY_PACKAGES`) |
| `install_blur` | instala ou reinstala o Blur my Shell na versão fixada (via `ego_install`) |
| `validate_options` | confere as opções que não dependem da paleta; um valor inválido para o script antes de qualquer mudança |
| `prompt_color`, `bashrc_prompt` | as cores 24 bits do PS1 e a parte do bloco do `~/.bashrc` que define o prompt |
| `current_mode` | `escuro` só com `color-scheme 'prefer-dark'`, como o app Configurações |
| `recall_palette`, `remember_palette` | leem e gravam a paleta lembrada (`~/.config/setup-ubuntu/paleta`) |
| `resolve_colors` | preenche `GLASS_TINT` e `PROMPT_*` com a paleta (e `ACCENT`, só com `--paleta`), só onde vieram vazios do ambiente |
| `list_palettes` | `--listar-paletas`, com amostras em cor 24 bits num terminal e a paleta lembrada |

Três trechos em Python embutidos (heredoc `<<'PY'`, rodados com `"$SETUP_PYTHON" -I -`): `strv`, `ego_install` e `blur_pipeline`. O Python entra onde o `gsettings` da linha de comando é ruim: listas sem duplicar, variants aninhados (`a{sa{sv}}`) e download com conferência de SHA-256 e extração segura. Fora deles há só um `python3 -c` de uma linha, em `apply_wallpaper`, para montar as URIs `file://` dos papéis de parede.

## Princípios

- **Idempotente:** rodar de novo não duplica nada. Arquivos iguais aparecem como "(sem mudanças)", listas não repetem itens e blocos são substituídos.
- **Tolerante a versões:** a chave não existe? Avisa e segue. O efeito do Blur my Shell não existe? Usa uma reserva. O GNOME é diferente do esperado? Avisa.
- **Não destrutivo:** faz backup antes de mudar, edita só dentro do próprio bloco nos dotfiles e só remove o que o próprio script instalou.
- **Privilégio mínimo:** nunca roda como root, e o `sudo` aparece só para `apt-get`, `add-apt-repository` e `chsh` (este último só para desfazer o zsh de versões anteriores, na execução normal ou no `--restore`, e só com um shell de `/etc/shells`). O `PATH` é fixo nas pastas do sistema, para nenhum executável do usuário interceptar o `sudo`.
- **Só repositórios oficiais:** APT do Ubuntu (main + universe) e extensions.gnome.org. Nada de PPA nem `curl | sh`.
- **Nada se atualiza sozinho:** pacote só do APT; extensão da loja só com `version_tag` e SHA-256 fixos no script. O app Extensões não é instalado, porque com ele o Shell atualizaria as extensões sem revisão (ver [seguranca.md](seguranca.md)).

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
- **`write_managed` sobrescreve o arquivo inteiro** (a paleta do Ptyxis, o `metadata.json` da `dock-peek`…). O que o usuário editou à mão nesses arquivos se perde na próxima execução, embora fique no backup.
- **O bloco gerenciado sempre vai para o fim do arquivo.** Isso é proposital: no `~/.bashrc`, ele precisa ser o último a definir o prompt.
- **O PS1 só referencia `${__setup_ubuntu_git}`.** Nunca monte o PS1 com o nome do branch dentro dele (num `PROMPT_COMMAND` que reatribui o PS1, por exemplo): o conteúdo passaria pela expansão do prompt, e um branch chamado `$(comando)` rodaria. É a classe do CVE-2024-41815 do Starship.
- **O `PATH` do script é fixo.** Um comando novo precisa existir em `/usr/sbin`, `/usr/bin`, `/sbin` ou `/bin`.
- **dock-peek** declara só o `SHELL_MAJOR` atual. Depois de um upgrade do GNOME, o script precisa rodar de novo.

## Como adicionar uma etapa

1. Crie `apply_<algo>()` começando com `step "Descrição"`, na seção numerada certa.
2. Chame a função em `main()`, depois de `make_backup`, e atualize `TOTAL_STEPS`.
3. Grave configurações só com `gset`, `xset` ou `strv`, nunca com `gsettings set` direto.
4. Confira se o caminho do schema está em `DCONF_PATHS`; se não estiver, acrescente.
5. Para arquivos, use `write_managed` (o arquivo é todo do script) ou `upsert_block` (o arquivo é do usuário).
6. Pacotes novos vão em `PACKAGES`, só do APT oficial. Uma extensão da loja nova entra só com `version_tag` e SHA-256 fixos, como o Blur my Shell, e passa pela análise de [seguranca.md](seguranca.md). Para aposentar uma, mova-a para `RETIRED_EXTENSIONS` (o script a remove) ou `LEGACY_EXTENSIONS` (o script avisa e o `remover-dependencias.sh` a remove).
7. Opções novas: declare em `Opções`, valide em `validate_options` (com casos em `teste_validacao_das_opcoes`) e documente em [configuracao.md](configuracao.md).
8. Registre o resultado com `APPLIED+=(…)`, e com `NEED_RELOGIN+=(…)` se depender de logout.
9. Escreva um teste em `tests/` para o que a etapa faz (e confira que ele falha sem ela; ver [testes.md](testes.md#escrevendo-um-teste)).
10. Atualize [etapas.md](etapas.md), [roadmap.md](roadmap.md) e, se houver uma escolha não óbvia, [decisoes.md](decisoes.md).

## Como testar

- **`tests/executar.sh`**: os testes automáticos (estáticos, paletas, unidade e integração), que também rodam no GitHub a cada merge na `deploy`. Não tocam a sua sessão. Ver [testes.md](testes.md).
- O ideal é rodar numa **VM com Ubuntu 26.04**: o script altera a sessão de verdade e usa `sudo` (pacotes e, para quem usou uma versão antiga, a volta do shell de login).
- Rode **duas vezes**. Na segunda, os arquivos devem aparecer como "(sem mudanças)" e nenhum aviso novo deve surgir.
- Teste `--restore` e confira se dconf, dotfiles, extensões e shell voltaram ao que eram.
- Teste as variações que mudam o caminho do código: sem paleta nenhuma, `--paleta NOME` com `--escuro` e com `--claro` (inclusive a `neutro`, que grava um wallpaper diferente em cada chave; troque o modo pelas Configurações rápidas e veja o papel de parede acompanhar), sem `--paleta` depois de uma execução com paleta (terminal, prompt e vidro mantêm a cor; destaque e papel de parede não são regravados), `--sem-paleta`, `--escuro`/`--claro` sem paleta, `DOCK_PEEK_MS=0`, `TERMINAL_BLUR=0`, `USE_LOCATION=0`, `GLASS_TINT=#rrggbb`.
- Paletas: `tools/extrair-paletas.py` mostra a tabela de contraste de cada variante e `--previa ARQ.html` gera uma prévia com o prompt simulado.
- Versão fixada: com o Blur my Shell instalado, `cat ~/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/.setup-ubuntu-sha256` deve mostrar o `EXT_BLUR_SHA256`, e o `metadata.json` não deve ter `unlock-dialog`. Bloqueie a sessão e confira em `journalctl --user -b /usr/bin/gnome-shell` que a extensão foi desligada e religada sem erro.
- Prompt: entre num repositório, numa subpasta dele, numa worktree e num repositório com HEAD solto. Um `.git/HEAD` com `ref: refs/heads/$(touch /tmp/x)` deve aparecer como texto, sem criar o arquivo.
- `remover-dependencias.sh`: numa VM que rodou uma versão antiga do script, rode primeiro com `--simular` e confira o plano; depois aplique e rode de novo (a segunda execução não deve encontrar nada). Ele também pode ser testado sem VM, com HOME falso e um D-Bus privado (`dbus-run-session`).
