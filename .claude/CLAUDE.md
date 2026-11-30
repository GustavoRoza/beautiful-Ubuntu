# beautiful-Ubuntu: memória do projeto

## O que é

Um único script Bash, `setup-ubuntu.sh`, que personaliza o **Ubuntu 26.04 LTS (GNOME 50, Wayland)**: fontes Inter e Hack, vidro do Blur my Shell, dock, Alt+Tab por área, clipboard e luz noturna. Com `--paleta NOME`, aplica as cores de um wallpaper de `wlppr/` (destaque nativo, Ghostty/Ptyxis, prompt Starship, tom do vidro) e o próprio wallpaper (na `neutro`, um par preto/branco, um para cada modo: o GNOME troca junto com o modo); `--escuro`/`--claro` escolhem o modo. A paleta fica lembrada em `~/.config/setup-ubuntu/paleta`: sem `--paleta`, ela continua no terminal, no prompt e no vidro, mas destaque, tema e papel de parede não são regravados; `--sem-paleta` a esquece. Sem paleta nenhuma, não mexe em cores nem no papel de parede.
**Objetivo:** melhorar o script aos poucos para deixar o Ubuntu cada vez mais bonito. As ideias estão em `docs/roadmap.md`.

## Idioma

Comentários, mensagens do script, documentação e commits em **português do Brasil**.

## Mapa

- `setup-ubuntu.sh`: arquivo único, com uma função por etapa (12 etapas chamadas por `main()`).
- `tools/extrair-paletas.py`: tira as paletas (variantes escura e clara) dos wallpapers de `wlppr/` (um par `NOME_escuro`/`NOME_claro` vira uma paleta só; imagem sem cor vira a `neutro`, em cinzas) e grava o bloco entre `# >>> paletas` e `# <<< paletas <<<` do script (`--atualizar`). Precisa do Pillow; o script não. Esse bloco não se edita à mão.
- `wlppr/`: os wallpapers, um por paleta (ou um par `_escuro`/`_claro`, como na `neutro`).
- `docs/`: `etapas.md` (o que cada etapa faz), `configuracao.md` (parâmetros, paleta lembrada e variáveis de ambiente), `extensoes.md`, `backup-e-restauracao.md`, `arquitetura.md` (funções utilitárias, armadilhas, checklist de etapa nova), `decisoes.md` (o porquê das escolhas), `roadmap.md`.

## Regras ao mexer no script

- Grave no gsettings só com `gset`/`xset`/`strv` (e volte ao padrão com `greset`), que pulam chaves inexistentes. Nunca use `gsettings set` nem `gsettings reset` direto.
- Chave nova fora de `DCONF_PATHS`: acrescente o caminho, senão o `--restore` não a desfaz.
- Arquivos: `write_managed` quando o arquivo é todo do script, `upsert_block` quando o arquivo é do usuário (dotfiles), `remove_managed` para apagar um arquivo do script.
- Etapas que alteram configuração vêm depois de `make_backup`. Ao adicionar ou remover uma etapa, atualize `TOTAL_STEPS`.
- As linhas 2–12 do script são o texto do `--help` (o intervalo está em `usage()`).
- Cor só com paleta (ou com uma variável de ambiente explícita). O que o script regenera a cada execução (terminal, prompt, vidro) usa `[[ -n $PALETA ]]` e vale também com a paleta lembrada; configurações do sistema (destaque, papel de parede) usam `[[ $PALETA_ORIGEM == pedida ]]` e só mudam com `--paleta` explícito.
- Mantenha o script idempotente, tolerante a versões (avisar e seguir) e restrito a repositórios oficiais (APT do Ubuntu + extensions.gnome.org).
- Antes de reverter uma escolha existente, leia `docs/decisoes.md`.
- **O shell de login não é alterado:** o usuário quer o Bash de sempre. Mudanças de visual do shell vão no bloco do `~/.bashrc`, nunca num `chsh` para outro shell.

## Ao mudar o script, atualize a documentação junto

`docs/etapas.md` e `docs/configuracao.md` (se mudou comportamento ou opção), `docs/roadmap.md` (marcar item feito) e `docs/decisoes.md` (escolha não óbvia). O README é o guia de uso: o bloco "Todas as formas de usar", a tabela de paletas e a tabela "O que cada comando muda" precisam acompanhar qualquer mudança de parâmetro, de paleta ou de comportamento. A referência completa (todas as variáveis, etapas, backup) fica em `docs/`, não no README.

## Testes

- `bash -n setup-ubuntu.sh` e `shellcheck -s bash -S style setup-ubuntu.sh` (shellcheck 0.9.0 instalado em 2026-11-28).
- A máquina de desenvolvimento é Zorin OS 18.1 com GNOME 46, não Ubuntu 26.04: chaves como `accent-color` não existem nela, e o Starship não está no APT dela.
- **Não rode o script na sessão do usuário sem pedir.** Ele muda o desktop de verdade e usa `sudo` (pacotes e, para quem rodou uma versão antiga que usava o zsh, `chsh` de volta ao Bash). O ideal é testar numa VM.
