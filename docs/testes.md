# Testes

Os testes ficam em [`tests/`](../tests) e rodam no GitHub a cada merge na `deploy` (ver [o fluxo de contribuição](../README.md#como-contribuir)). Eles conferem a integridade dos dois scripts: que a sintaxe e as regras de segurança continuam valendo, que as paletas estão em dia com os wallpapers, que cada função faz o que promete e que o `setup-ubuntu.sh` roda inteiro, de novo sem mudar nada, e se desfaz com `--restore`.

São Bash puro, sem framework nem dependência nova. Cada teste é uma função `teste_*` e roda num processo próprio.

## Como rodar

```bash
tests/executar.sh                       # todos os grupos
tests/executar.sh estatico unidade      # só alguns: estatico paletas unidade integracao
TESTES_MANTER=1 tests/executar.sh unidade   # mantém os HOMEs falsos, para investigar uma falha
```

Rode como usuário comum. Um teste que não tem o que precisa na máquina (o `shellcheck`, o Pillow, o GNOME) é **pulado** (↷) na sua máquina e **falha** no CI.

### Eles não tocam a sua sessão

Rodar os testes na máquina de quem desenvolve é seguro:

- cada teste ganha um **HOME vazio** num diretório temporário (`novo_home`), apagado no fim;
- o `tests/executar.sh` desliga o D-Bus da sessão (`DBUS_SESSION_BUS_ADDRESS`) e troca o `XDG_RUNTIME_DIR` por um temporário. Sem isso, a GLib acharia o barramento em `/run/user/…/bus` mesmo sem a variável;
- o que grava no dconf roda num **D-Bus privado** (`com_dbus`, com `dbus-run-session` e `env -i`). O `dconf-service` desse barramento grava no HOME do teste;
- a integração só roda o `setup-ubuntu.sh` se todos os pacotes de `PACKAGES` já estiverem instalados. Senão, ele chamaria `sudo apt-get install`;
- o `remover-dependencias.sh` roda com o `sudo` e o `dpkg` substituídos por funções que só imprimem.

## O que cada grupo confere

| Grupo | O que confere | Precisa de |
|---|---|---|
| `estatico` | `bash -n` e `shellcheck` (scripts e testes), sintaxe da ferramenta, `--help` = linhas 2–12, `TOTAL_STEPS` = número de etapas, e as **regras de segurança**: `PATH` fixo logo no início, `gsettings set/reset` só dentro de `gset`/`greset`, todo `sudo chsh` depois de `valid_shell`, nada de PPA, `curl \| sh`, `pip`, `snap` ou `flatpak install`, Python sempre com `-I`, extensão da loja só com `version_tag` e SHA-256 fixos (e nunca pela API "versão mais nova"), as dependências retiradas fora de `PACKAGES`/`EXTENSIONS` e a prévia das paletas sem nada externo | `shellcheck` |
| `paletas` | o bloco de paletas do script é igual ao que `tools/extrair-paletas.py --bash` gera a partir de `wlppr/` (ninguém o editou à mão nem esqueceu de regenerar), cada paleta tem cores `#rrggbb`, 16 cores ANSI e destaque válidos nos dois modos, os wallpapers dela existem e todo wallpaper pertence a uma paleta | `python3-pil` |
| `unidade` | funções carregadas sem o `main`. O prompt: branch na raiz, em subpasta, com HEAD solto e em worktree; **repositório hostil** (`$(…)`, crases e sequências de escape no `.git/HEAD` não rodam nem chegam à tela); HEAD que é FIFO, HEAD de 5 MB e arquivos **esparsos de 64 GB** não travam o prompt; o `PROMPT_COMMAND` de antes (vte.sh) fica. Também: permissão dos dotfiles, bloco idempotente, dotfile com symlink, todas as validações de opção, `valid_shell`, detecção dos apps que atualizam extensões, aviso de restos de versões antigas, erro de linha de comando que para antes de mudar qualquer coisa, e o `--restore` com uma pasta `remocao-*` do `remover-dependencias.sh` ao lado dos backups (ela não tem `files.tsv` e não pode derrubar a restauração) | — |
| `integracao` | o `setup-ubuntu.sh` de verdade: `--paleta azul --escuro` (confere dconf, arquivos, extensão na versão fixada e fora da tela de bloqueio, backup fechado), uma 2ª execução que **não regrava nada** nem traz avisos novos, `--sem-paleta`, `--restore` (tudo volta, inclusive o `~/.bashrc` 0600), a paleta `neutro` (um wallpaper por modo), opções inválidas que param antes do backup, o pin recusando hash errado e versão que sumiu, e o `remover-dependencias.sh` num computador que rodou a versão antiga (plano, `--simular`, remoção só do que o script instalou, histórico só com confirmação, segunda execução sem nada a fazer) | GNOME, `dbus-run-session`, rede |

Na sua máquina, a integração confere o que existir: sem a chave `accent-color` (GNOME < 47), a Ubuntu Dock ou o Ptyxis, essas verificações são puladas com um aviso. No CI, no Ubuntu 26.04, todas são obrigatórias.

## No GitHub

O workflow [`.github/workflows/testes.yml`](../.github/workflows/testes.yml) roda:

- em todo **push na `deploy`**, ou seja, a cada merge;
- em todo **pull request para a `deploy` ou para a `main`**;
- à mão, em *Actions › Testes › Run workflow*.

Os testes são dois jobs, ambos num container `ubuntu:26.04`, o sistema para o qual o script foi feito:

| Job | Grupos | Pacotes (APT do Ubuntu) |
|---|---|---|
| Estáticos, paletas e unidade | `estatico paletas unidade` | `shellcheck`, `python3-pil` |
| Integração | `integracao` | `gnome-shell`, `gnome-shell-ubuntu-extensions`, `ptyxis`, fontes, dconf e D-Bus |

Sem sessão gráfica: o GNOME entra pelos schemas e pelo `gnome-shell --version`, que é tudo o que o script pergunta a ele. Os testes rodam como um usuário comum (`testes`), porque o script se recusa a rodar como root.

O workflow segue as mesmas regras do script:
- permissão só de leitura (`contents: read`);
- `actions/checkout` fixada pelo SHA do commit, e não pela tag;
- `persist-credentials: false`;
- pacotes só do APT.

Uma falha aparece como anotação no PR, com o motivo.

Um terceiro job, **"PR para a main vem da deploy"**, só roda nos PRs para a `main`: ele falha se a origem não for a branch `deploy` deste repositório (um fork com uma branch chamada `deploy` não conta). O nome da branch chega ao script por variável de ambiente, porque é escolhido por quem abre o PR.

### Proteção das branches

No GitHub, a `deploy` e a `main` estão protegidas:

| Regra | `deploy` | `main` |
|---|---|---|
| Só por pull request (sem push direto, sem force push, sem apagar a branch) | sim | sim |
| Verificações obrigatórias, vindas do GitHub Actions | os dois jobs de teste | os dois jobs de teste e "PR para a main vem da deploy" |
| Branch em dia com a de destino antes do merge | sim | sim |
| Conversas do PR resolvidas | sim | sim |

Aprovação não é exigida, porque quem mantém o projeto não pode aprovar o próprio PR. Mas só quem tem acesso de escrita faz o merge. Administradores podem passar por cima das regras: é o que permite avançar a `deploy` até a `main` depois de uma versão (`git push origin deploy`, ver o [README](../README.md#como-contribuir)).

## O que os testes não cobrem

Nada aqui substitui uma sessão GNOME de verdade. Continua manual, numa VM com Ubuntu 26.04:

- o visual: o vidro, a dock aparecendo ao trocar de área, as cores do prompt no Ptyxis;
- o Blur my Shell sendo desligado e religado ao bloquear e desbloquear a sessão (`journalctl --user -b /usr/bin/gnome-shell` sem erros);
- o `sudo` de verdade: instalação de pacotes num sistema sem eles, `chsh` de volta do zsh, `apt-get remove` no `remover-dependencias.sh`.

## Escrevendo um teste

1. Escolha o grupo e crie uma função `teste_o_que_ele_confere` em `tests/<grupo>.sh`. O nome vira a linha do relatório.
2. Comece com `novo_home` e, se precisar das funções do script, `carregar` (`carregar "$RAIZ/remover-dependencias.sh"` para o outro script). Para o dconf, use `com_dbus`, `dconf_le` e `roda_setup`.
3. Use as asserções de `tests/lib.sh`: `igual`, `contem`, `nao_contem`, `existe`, `nao_existe`, `falha`, e `requer` para o que a máquina precisa ter.
4. **Confira que o teste falha** quando o defeito existe. Numa cópia do repositório, quebre o código de propósito (tire a validação, troque o `head -c` por `cat`…), rode o grupo e veja o teste ficar vermelho. Foi assim que os testes atuais foram conferidos: 32 defeitos introduzidos, 32 detectados. Dois furos apareceram assim: o `read -n` do Bash não conta bytes nulos, e um `timeout` não mata um Bash interativo.
