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
- `tests/`: os testes em Bash puro (`tests/executar.sh [estatico paletas unidade integracao]`, utilitários em `tests/lib.sh`). Ver `docs/testes.md`.
- `.github/workflows/testes.yml`: roda os testes num container do Ubuntu 26.04 a cada push na `deploy` e em todo PR para a `deploy` ou a `main`.
- `docs/`: `etapas.md` (o que cada etapa faz), `configuracao.md` (parâmetros, paleta lembrada e variáveis de ambiente), `extensoes.md`, `backup-e-restauracao.md`, `arquitetura.md` (funções utilitárias, armadilhas, checklist de etapa nova), `seguranca.md` (análise das dependências, a versão fixa do Blur my Shell e como atualizá-la), `testes.md` (o que cada grupo confere e como escrever um teste), `decisoes.md` (o porquê das escolhas), `roadmap.md`.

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
- Opção nova é validada em `validate_options` (os valores vão dentro de literais do gsettings), com casos bons e ruins em `teste_validacao_das_opcoes` (`tests/unidade.sh`).
- Antes de reverter uma escolha existente, leia `docs/decisoes.md`.
- **O shell de login não é alterado:** o usuário quer o Bash de sempre. Mudanças de visual do shell vão no bloco do `~/.bashrc`, nunca num `chsh` para outro shell.

## Branches e contribuição

O repositório é público e recebe contribuições. O fluxo, descrito para pessoas no README (seção "Como contribuir"):

- **`deploy`** é a branch de integração: todo trabalho parte dela (`git switch --no-track -c NOME origin/deploy`) e volta por pull request **para a `deploy`**. Os testes do GitHub rodam no PR e de novo depois do merge (push na `deploy`).
- **`main`** é a versão estável, a que o `git clone` traz. Ela só recebe a `deploy`, por um PR da `deploy` para a `main`, aberto por quem mantém o projeto com a `deploy` verde. O merge é um *merge commit* (sem squash nem rebase). Depois, a `deploy` avança até a `main` com `git merge --ff-only origin/main`.
- **A `main` e a `deploy` estão sempre em dia uma com a outra.** A `main` nunca fica à frente da `deploy`: logo depois de todo merge da `deploy` na `main`, a `deploy` avança até a `main` (`git fetch origin && git switch deploy && git merge --ff-only origin/main && git push origin deploy`; é o único push direto permitido na `deploy`). A `deploy` só fica à frente da `main` com mudanças já mergeadas esperando a próxima versão. Para conferir: `git fetch origin && git rev-list --count origin/deploy..origin/main` precisa dar `0`. Se não der, avance a `deploy` antes de qualquer outra coisa (com o ok do usuário, porque é um push).
- **Toda branch nova nasce da `deploy` atualizada:** `git fetch origin && git switch --no-track -c NOME origin/deploy`, e o primeiro push é `git push -u origin NOME`. O `--no-track` importa: sem ele, a branch nova acompanha a `origin/deploy`, um `git pull` traz a `deploy` e um `git push` é recusado. Nunca crie a branch a partir da `main`, de outra branch de trabalho ou de uma `deploy` local desatualizada.
- Nunca faça commit nem push direto na `main` ou na `deploy`, nem abra PR de uma branch de trabalho para a `main`. As duas são protegidas no GitHub (PR obrigatório, testes obrigatórios; na `main`, também o job "PR para a main vem da deploy"). Os nomes dos jobs em `.github/workflows/testes.yml` são os das verificações exigidas: renomear um job exige atualizar a proteção.
- Commit, push, PR e merge só quando o usuário pedir.

## Ao mudar o script, atualize a documentação junto

`docs/etapas.md` e `docs/configuracao.md` (se mudou comportamento ou opção), `docs/roadmap.md` (marcar item feito), `docs/decisoes.md` (escolha não óbvia), um teste em `tests/` e `docs/testes.md` (se um grupo passou a conferir algo novo). O README é o guia de uso: o bloco "Todas as formas de usar", a tabela de paletas e a tabela "O que cada comando muda" precisam acompanhar qualquer mudança de parâmetro, de paleta ou de comportamento. A referência completa (todas as variáveis, etapas, backup) fica em `docs/`, não no README.

## Testes

- **`tests/executar.sh`** roda tudo (36 testes, ~30 s nesta máquina); antes de um PR, rode pelo menos `estatico paletas unidade`. Os testes nunca tocam a sessão do usuário: HOME falso, D-Bus privado (`com_dbus`), D-Bus da sessão desligado pelo executor, e a integração só roda o `setup-ubuntu.sh` com todos os `PACKAGES` já instalados (senão ele pediria `sudo`). Por isso podem rodar aqui, ao contrário do script.
- Comportamento novo ou corrigido vem com um teste. **Confira que o teste falha sem a mudança**: numa cópia do repositório, introduza o defeito e rode o grupo (os testes atuais pegaram 32 de 32 defeitos assim). Para um Bash interativo, use `timeout -s KILL` (ele ignora o SIGTERM).
- `bash -n` e `shellcheck -s bash -S style` nos dois scripts e em `tests/*.sh` (shellcheck 0.9.0 instalado em 2026-11-28; o CI usa o do Ubuntu 26.04, que é mais novo).
- A máquina de desenvolvimento é Zorin OS 18.1 com GNOME 46, não Ubuntu 26.04: chaves como `accent-color` não existem nela. Ela tem o app Extensões instalado (o aviso de atualização automática aparece nela) e não tem o Ptyxis.
- Os utilitários de `tests/lib.sh` (`novo_home`, `carregar`, `com_dbus`, `dconf_le`) servem também para investigar algo à mão sem tocar a sessão.
- **Não rode o script na sessão do usuário sem pedir.** Ele muda o desktop de verdade e usa `sudo` (pacotes e, para quem rodou uma versão antiga que usava o zsh, `chsh` de volta ao Bash). Os testes automáticos não substituem uma VM com Ubuntu 26.04 para o visual, a tela de bloqueio e o `sudo` (lista em `docs/testes.md`).
