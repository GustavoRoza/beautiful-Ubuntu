# beautiful-Ubuntu: memória do projeto

## O que é

Um único script Bash, `setup-ubuntu.sh`, que personaliza o **Ubuntu 26.04 LTS (GNOME 50, Wayland)**: modo escuro com destaque nativo, fontes Inter e Hack, vidro do Blur my Shell, dock, Alt+Tab por área, clipboard, luz noturna, Ghostty/Ptyxis em ciano e prompt Starship no Bash.
**Objetivo:** melhorar o script aos poucos para deixar o Ubuntu cada vez mais bonito. As ideias estão em `docs/roadmap.md`.

## Idioma

Comentários, mensagens do script, documentação e commits em **português do Brasil**.

## Mapa

- `setup-ubuntu.sh`: arquivo único, com uma função por etapa (12 etapas chamadas por `main()`).
- `docs/`: `etapas.md` (o que cada etapa faz), `configuracao.md` (variáveis de ambiente), `extensoes.md`, `backup-e-restauracao.md`, `arquitetura.md` (funções utilitárias, armadilhas, checklist de etapa nova), `decisoes.md` (o porquê das escolhas), `roadmap.md`.

## Regras ao mexer no script

- Grave no gsettings só com `gset`/`xset`/`strv`, que pulam chaves inexistentes. Nunca use `gsettings set` direto.
- Chave nova fora de `DCONF_PATHS`: acrescente o caminho, senão o `--restore` não a desfaz.
- Arquivos: `write_managed` quando o arquivo é todo do script, `upsert_block` quando o arquivo é do usuário (dotfiles).
- Etapas que alteram configuração vêm depois de `make_backup`. Ao adicionar ou remover uma etapa, atualize `TOTAL_STEPS`.
- As linhas 2–8 do script são o texto do `--help`.
- Mantenha o script idempotente, tolerante a versões (avisar e seguir) e restrito a repositórios oficiais (APT do Ubuntu + extensions.gnome.org).
- Antes de reverter uma escolha existente, leia `docs/decisoes.md`.
- **O shell de login não é alterado:** o usuário quer o Bash de sempre. Mudanças de visual do shell vão no bloco do `~/.bashrc`, nunca num `chsh` para outro shell.

## Ao mudar o script, atualize a documentação junto

`docs/etapas.md` e `docs/configuracao.md` (se mudou comportamento ou opção), `docs/roadmap.md` (marcar item feito) e `docs/decisoes.md` (escolha não óbvia). O README deve continuar curto.

## Testes

- `bash -n setup-ubuntu.sh` e `shellcheck setup-ubuntu.sh` (o shellcheck não estava instalado em 2026-11-28).
- **Não rode o script na sessão do usuário sem pedir.** Ele muda o desktop de verdade, usa `sudo` e troca o shell de login. O ideal é testar numa VM.
