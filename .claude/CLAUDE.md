# beautiful-Ubuntu: memória do projeto

## O que é

Um único script Bash, `setup-ubuntu.sh`, que personaliza o **Ubuntu 26.04 LTS (GNOME 50, Wayland)**: fontes Inter e Hack, vidro do Blur my Shell (numa versão fixa, conferida por SHA-256), dock, Alt+Tab por área e luz noturna. Com `--paleta NOME`, aplica as cores de um wallpaper de `wlppr/` (destaque nativo, Ptyxis, prompt do Bash, tom do vidro) e o próprio wallpaper (na `neutro`, um par preto/branco, um para cada modo: o GNOME troca junto com o modo); `--escuro`/`--claro` escolhem o modo. A paleta fica lembrada em `~/.config/setup-ubuntu/paleta`: sem `--paleta`, ela continua no terminal, no prompt e no vidro, mas destaque, tema e papel de parede não são regravados; `--sem-paleta` a esquece. Sem paleta nenhuma, não mexe em cores nem no papel de parede.
**Objetivo:** melhorar o script aos poucos para deixar o Ubuntu cada vez mais bonito. As ideias estão em `docs/roadmap.md`.

## Idioma

Comentários, mensagens do script, documentação e commits em **português do Brasil**.

## Mapa

- `setup-ubuntu.sh`: arquivo único, com uma função por etapa (12 etapas chamadas por `main()`).
- `remover-dependencias.sh`: tira de um computador que rodou uma versão antiga o que saiu por segurança (Clipboard Indicator, app Extensões, Starship, Ghostty), só o que o setup instalou, segundo os backups. Mostra o plano e pede confirmação (`--simular`, `--sem-perguntar`, `--apagar-historico`).
- `tools/extrair-paletas.py`: tira as paletas (variantes escura e clara) dos wallpapers de `wlppr/` (um par `NOME_escuro`/`NOME_claro` vira uma paleta só; imagem sem cor vira a `neutro`, em cinzas) e grava o bloco entre `# >>> paletas` e `# <<< paletas <<<` do script (`--atualizar`). Precisa do Pillow; o script não. Esse bloco não se edita à mão.
- `wlppr/`: os wallpapers, um por paleta (ou um par `_escuro`/`_claro`, como na `neutro`).
- `docs/`: `etapas.md` (o que cada etapa faz), `configuracao.md` (parâmetros, paleta lembrada e variáveis de ambiente), `extensoes.md`, `backup-e-restauracao.md`, `arquitetura.md` (funções utilitárias, armadilhas, checklist de etapa nova), `seguranca.md` (análise das dependências, a versão fixa do Blur my Shell e como atualizá-la), `decisoes.md` (o porquê das escolhas), `roadmap.md`.

## Regras ao mexer no script

- Grave no gsettings só com `gset`/`xset`/`strv` (e volte ao padrão com `greset`), que pulam chaves inexistentes. Nunca use `gsettings set` nem `gsettings reset` direto.
- Chave nova fora de `DCONF_PATHS`: acrescente o caminho, senão o `--restore` não a desfaz.
- Arquivos: `write_managed` quando o arquivo é todo do script, `upsert_block` quando o arquivo é do usuário (dotfiles), `remove_managed` para apagar um arquivo do script.
- Etapas que alteram configuração vêm depois de `make_backup`. Ao adicionar ou remover uma etapa, atualize `TOTAL_STEPS`.
- As linhas 2–12 do script são o texto do `--help` (o intervalo está em `usage()`).
- Cor só com paleta (ou com uma variável de ambiente explícita). O que o script regenera a cada execução (terminal, prompt, vidro) usa `[[ -n $PALETA ]]` e vale também com a paleta lembrada; configurações do sistema (destaque, papel de parede) usam `[[ $PALETA_ORIGEM == pedida ]]` e só mudam com `--paleta` explícito.
- Mantenha o script idempotente, tolerante a versões (avisar e seguir) e restrito a repositórios oficiais (APT do Ubuntu + extensions.gnome.org).
- **Nenhuma dependência que mude sozinha.** Pacote só do APT oficial. Extensão da loja só com `version_tag` e SHA-256 fixos no script (como `EXT_BLUR_*`) e depois de passar pela análise de `docs/seguranca.md`. Não instale o app Extensões (`gnome-shell-extension-prefs`) nem o Extension Manager: com eles o Shell atualiza as extensões sozinho. Não use `allow-extension-installation=false` como trava: ela também impede o carregamento das extensões de `~/.local/share`.
- Atualizar o Blur my Shell é trocar `EXT_BLUR_VERSION`, `EXT_BLUR_TAG` e `EXT_BLUR_SHA256` juntos, depois de ler o diff (procedimento em `docs/seguranca.md`).
- O `PATH` dos dois scripts é fixo (`/usr/sbin:/usr/bin:/sbin:/bin`): comando novo precisa existir ali. Todo `sudo chsh` passa por `valid_shell`.
- No prompt, o PS1 só **referencia** `${__setup_ubuntu_git}`; nunca interpole o nome do branch no PS1 (ele rodaria `$(…)` de um repositório hostil). O branch é lido do `.git/HEAD` pelo Bash, sem rodar o `git`.
- Opção nova é validada no `preflight` (os valores vão dentro de literais do gsettings).
- Antes de reverter uma escolha existente, leia `docs/decisoes.md`.
- **O shell de login não é alterado:** o usuário quer o Bash de sempre. Mudanças de visual do shell vão no bloco do `~/.bashrc`, nunca num `chsh` para outro shell.

## Ao mudar o script, atualize a documentação junto

`docs/etapas.md` e `docs/configuracao.md` (se mudou comportamento ou opção), `docs/roadmap.md` (marcar item feito) e `docs/decisoes.md` (escolha não óbvia). O README é o guia de uso: o bloco "Todas as formas de usar", a tabela de paletas e a tabela "O que cada comando muda" precisam acompanhar qualquer mudança de parâmetro, de paleta ou de comportamento. A referência completa (todas as variáveis, etapas, backup) fica em `docs/`, não no README.

## Testes

- `bash -n` e `shellcheck -s bash -S style` no `setup-ubuntu.sh` e no `remover-dependencias.sh` (shellcheck 0.9.0 instalado em 2026-11-28).
- A máquina de desenvolvimento é Zorin OS 18.1 com GNOME 46, não Ubuntu 26.04: chaves como `accent-color` não existem nela. Ela tem o app Extensões instalado (o aviso de atualização automática aparece nela) e não tem o Ptyxis.
- Para testar funções sem tocar na sessão: `head -n -1 setup-ubuntu.sh > lib.sh` e `source` com `HOME` falso; para o que grava no dconf, `env -i HOME=… XDG_RUNTIME_DIR=… dbus-run-session -- bash …` (D-Bus privado, dconf no HOME falso).
- **Não rode o script na sessão do usuário sem pedir.** Ele muda o desktop de verdade e usa `sudo` (pacotes e, para quem rodou uma versão antiga que usava o zsh, `chsh` de volta ao Bash). O ideal é testar numa VM.
