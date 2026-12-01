# beautiful-Ubuntu

Um script que deixa o **Ubuntu 26.04 LTS (GNOME 50, Wayland)** mais bonito e agradável de usar, numa execução só. Ele instala o que falta, ajusta o GNOME, faz backup antes de mudar qualquer coisa e pode ser rodado de novo quantas vezes você quiser.

## O que ele faz

- **Paletas dos wallpapers:** com `--paleta`, as cores de um dos wallpapers de `wlppr/` viram o destaque do GNOME, o tema Yaru, o terminal, o prompt e o tom do vidro, e o próprio wallpaper vira o papel de parede. A `neutro`, em preto e branco, tem um wallpaper para cada modo, e o GNOME troca entre eles sozinho.
- **Aparência:** fontes Inter (interface) e Hack (monoespaçada). Sem paleta, as cores do sistema ficam como estão.
- **Efeito de vidro:** "Liquid Glass" na barra de cima, na dock, nos menus e nas notificações; vidro fosco na visão geral e atrás do terminal (via Blur my Shell).
- **Dock:** embaixo, centralizada, com auto-ocultar inteligente, mostra só os apps da área de trabalho atual, troca de área com a rolagem do mouse e aparece por um instante quando você troca de área.
- **Uso diário:** Alt+Tab só da área atual, luz noturna automática do pôr ao nascer do sol.
- **Terminal:** Ptyxis translúcido; com paleta, o tema dela e o prompt no mesmo tom. O Bash de sempre, com completions coloridas, e o prompt feito só por ele.
- **Poucas dependências, nenhuma que mude sozinha:** pacotes só do APT oficial e uma única extensão de terceiros (o Blur my Shell), numa versão fixa conferida por SHA-256. Detalhes em [`docs/seguranca.md`](docs/seguranca.md).
- **Pode rodar de novo sem medo:** o script é idempotente, faz backup antes de mudar qualquer coisa e desfaz tudo com `--restore`.

## Antes de começar

- Ubuntu 26.04 LTS com GNOME 50 na sessão Wayland. Em outras versões o script avisa e tenta seguir mesmo assim.
- Rode como **usuário comum** (sem `sudo` na frente), num terminal aberto **dentro da sessão gráfica**. O script pede a senha do `sudo` sozinho quando precisa instalar pacotes e, para quem usou uma versão antiga que trocava o shell para o zsh, para voltar ao Bash.
- Internet, para baixar os pacotes do APT e o Blur my Shell do extensions.gnome.org.

## Instalação

```bash
sudo apt install git                       # só se o git ainda não estiver instalado
git clone https://github.com/GustavoRoza/beautiful-Ubuntu.git
cd beautiful-Ubuntu
```

Use o script sempre de dentro dessa pasta: ele pega os wallpapers das paletas em `wlppr/`, ao lado dele. Para atualizar, rode `git pull` e o script de novo. O clone traz a `main`, a versão estável: as mudanças só chegam a ela depois de testadas na `deploy` (ver [Como contribuir](#como-contribuir)).

## Começo rápido

```bash
./setup-ubuntu.sh --listar-paletas         # 1. veja as paletas e escolha uma
./setup-ubuntu.sh --paleta azul            # 2. aplique tudo com ela
                                           # 3. saia da sessão e entre de novo (logout/login)
```

## Todas as formas de usar

Toda execução aplica a personalização inteira (fontes, vidro, dock, Alt+Tab, luz noturna e terminal). Os parâmetros só decidem duas coisas: as **cores** (a paleta) e o **modo** (claro ou escuro). A ordem dos parâmetros não importa.

```bash
# ── Ajuda e consulta: só mostram informação, não mudam nada ──────────────────────
./setup-ubuntu.sh --help                     # resumo das opções
./setup-ubuntu.sh --listar-paletas           # paletas, amostra das cores, wallpaper de cada uma
                                             # e a paleta lembrada, se houver

# ── Sem paleta ───────────────────────────────────────────────────────────────────
./setup-ubuntu.sh                            # aplica tudo sem mexer nas cores nem no papel de parede
                                             # (se você já usou --paleta antes, veja "paleta lembrada")

# ── Com paleta: amarelo, azul, ciano, neutro, verde ou vermelho ──────────────────
./setup-ubuntu.sh --paleta azul              # destaque, tema, terminal, prompt, vidro e papel de parede
./setup-ubuntu.sh --paleta=azul              # o mesmo, escrito com "="
./setup-ubuntu.sh --paleta verde             # trocar de paleta é só rodar de novo com outra
./setup-ubuntu.sh --paleta neutro            # preto e branco: wallpaper preto no modo escuro e branco
                                             # no claro (o GNOME troca sozinho quando o modo muda)

# ── Modo claro ou escuro (com ou sem paleta) ─────────────────────────────────────
./setup-ubuntu.sh --escuro                   # põe o sistema no modo escuro
./setup-ubuntu.sh --claro                    # põe o sistema no modo claro
                                             # sem nenhum dos dois, o modo atual do sistema fica

# ── Paleta + modo ────────────────────────────────────────────────────────────────
./setup-ubuntu.sh --paleta azul --escuro     # paleta azul, variante escura, sistema escuro
./setup-ubuntu.sh --paleta verde --claro     # paleta verde, variante clara, sistema claro
./setup-ubuntu.sh --claro --paleta ciano     # a ordem não importa
./setup-ubuntu.sh --paleta neutro --claro    # preto e branco, sistema claro e papel de parede branco

# ── Rodar de novo com a paleta lembrada ──────────────────────────────────────────
./setup-ubuntu.sh                            # a última paleta continua no terminal, no prompt e no vidro
./setup-ubuntu.sh --claro                    # modo claro, e a paleta lembrada passa para a variante clara
./setup-ubuntu.sh --escuro                   # modo escuro, e ela volta para a variante escura

# ── Tirar a paleta ───────────────────────────────────────────────────────────────
./setup-ubuntu.sh --sem-paleta               # esquece a paleta: terminal, prompt e vidro ficam sem cor
./setup-ubuntu.sh --sem-paleta --escuro      # sem paleta e com o sistema no modo escuro

# ── Ajustes finos por variável de ambiente (antes do comando; valem só nesta execução)
ACCENT=purple ./setup-ubuntu.sh                          # só a cor de destaque, sem paleta
ACCENT=pink ./setup-ubuntu.sh --paleta azul              # paleta azul com destaque rosa (a variável vence)
TERMINAL_OPACITY=0.95 ./setup-ubuntu.sh                  # terminal menos transparente
UI_FONT="Inter 12" MONO_FONT="Hack 12" ./setup-ubuntu.sh # fontes maiores
DOCK_ICON_SIZE=36 ./setup-ubuntu.sh                      # ícones da dock menores
DOCK_PEEK_MS=0 ./setup-ubuntu.sh                         # a dock não aparece ao trocar de área
GLASS_BLUR=48 ./setup-ubuntu.sh                          # vidro bem fosco (0 = transparente)
GLASS_TINT=#06b6d4 ./setup-ubuntu.sh                     # tom do vidro escolhido à mão
NIGHT_LIGHT_TEMP=2700 ./setup-ubuntu.sh                  # luz noturna mais alaranjada
PROMPT_USER_COLOR=#2563eb ./setup-ubuntu.sh --paleta azul  # uma cor do prompt à mão (só com paleta)
GLASS_BLUR=20 DOCK_ICON_SIZE=48 ./setup-ubuntu.sh --paleta vermelho --claro  # tudo junto

# ── Desfazer ─────────────────────────────────────────────────────────────────────
./setup-ubuntu.sh --restore                  # volta ao estado de antes da primeira execução
ls ~/setup-ubuntu-backup/                    # lista os backups (um por execução)
./setup-ubuntu.sh --restore ~/setup-ubuntu-backup/20261128-153000   # volta a um backup específico
```

### As paletas

Cada paleta sai de um wallpaper de `wlppr/` e tem uma variante escura e uma clara. Rode `./setup-ubuntu.sh --listar-paletas` para ver uma amostra das cores no terminal.

A `neutro` é diferente: sai de um par de wallpapers, um preto e um branco. O script grava os dois e o GNOME mostra o do modo atual, então trocar o modo (até pelas Configurações rápidas) já troca o papel de parede. O prompt e o terminal ficam em tons de cinza, mas as cores ANSI continuam coloridas: erro em vermelho, diff em verde. O destaque é o `slate`, o cinza-azulado do GNOME (não existe um cinza puro).

| Paleta | Wallpaper | Destaque do GNOME |
|---|---|---|
| `amarelo` | [amarelo e violeta](wlppr/wallpaper_ubuntu_8k_amarelo_violeta.png) | `yellow` |
| `azul` | [azul e âmbar](wlppr/wallpaper_ubuntu_8k_azul_ambar.png) | `blue` |
| `ciano` | [ciano](wlppr/wallpaper_ubuntu_8k_ciano.png) | `teal` |
| `neutro` | [preto](wlppr/wallpaper_ubuntu_8k_neutro_escuro.png) no modo escuro e [branco](wlppr/wallpaper_ubuntu_8k_neutro_claro.png) no claro | `slate` |
| `verde` | [verde e magenta](wlppr/wallpaper_ubuntu_8k_verde_magenta.png) | `green` |
| `vermelho` | [vermelho e dourado](wlppr/wallpaper_ubuntu_8k_vermelho_dourado.png) | `red` |

### O que cada comando muda

A paleta fica **lembrada** em `~/.config/setup-ubuntu/paleta`. Sem `--paleta`, ela continua no que o script gera do zero a cada execução (terminal, prompt e vidro), mas o destaque, o tema e o papel de parede não são regravados: assim, o que você mudar depois no app Configurações continua valendo.

| Comando | Destaque e tema | Papel de parede | Terminal, prompt e vidro | Modo do sistema |
|---|---|---|---|---|
| `./setup-ubuntu.sh` (nunca usou paleta) | não muda | não muda | sem cores de paleta | não muda |
| `--paleta azul` | azul | o da paleta azul | azuis, na variante do modo atual | não muda |
| `--paleta azul --claro` | azul, tema claro | o da paleta azul | azuis, variante clara | claro |
| `--paleta neutro` | slate | os dois da `neutro`; o GNOME mostra o do modo | cinzas, na variante do modo atual | não muda |
| `./setup-ubuntu.sh` (depois de uma paleta) | fica como está | fica como está | continuam na paleta lembrada | não muda |
| `--claro` ou `--escuro` | o destaque fica; o tema troca para o modo | fica como está (com a `neutro`, o GNOME passa para o wallpaper do modo) | variante do modo, se houver paleta | o pedido |
| `--sem-paleta` | fica como está | fica como está | sem cores de paleta | não muda |
| `--restore` | volta ao de antes | volta ao de antes | volta ao de antes | volta ao de antes |

### Regras das combinações

- **Não combinam:** `--escuro` com `--claro`, e `--paleta` com `--sem-paleta`. Uma paleta que não existe ou uma opção desconhecida também param o script. Nesses casos ele para **antes de mudar qualquer coisa** e diz o porquê.
- `--help` e `--listar-paletas` só mostram informação; nada é aplicado.
- `--restore` só restaura: `--paleta`, `--sem-paleta`, `--escuro` e `--claro` são ignorados junto com ele.
- As **variáveis de ambiente não ficam salvas.** Na próxima execução sem elas, vale o padrão de novo: depois de `DOCK_ICON_SIZE=36 ./setup-ubuntu.sh`, rodar só `./setup-ubuntu.sh` devolve a dock ao tamanho padrão (40). Só a paleta é lembrada.
- **Prioridade das cores:** variável de ambiente > paleta > nada. As `PROMPT_*` só têm efeito com uma paleta (sem ela, o prompt não é configurado e o script avisa).

A lista completa de variáveis, com padrões e valores aceitos, está em [`docs/configuracao.md`](docs/configuracao.md).

## Depois de rodar

- **Valem na hora:** modo, destaque, papel de parede, fontes, luz noturna, dock, Alt+Tab e as configurações do terminal. O prompt novo aparece nos terminais abertos depois.
- **Pedem logout/login:** as extensões instaladas pela primeira vez (o vidro e o aviso da dock ao trocar de área). No Wayland o GNOME Shell não pode ser reiniciado, então saia da sessão e entre de novo.
- **Trocou o modo pelo app Configurações?** As cores do terminal, do prompt e do vidro são calculadas para um modo e não acompanham a troca sozinhas. Rode `./setup-ubuntu.sh` de novo (ou já troque o modo com `--claro`/`--escuro`). Com a `neutro`, o papel de parede é o único que acompanha a troca, porque quem o escolhe é o GNOME.
- No fim, o script mostra um resumo do que aplicou e do que ainda depende do logout/login.

## Já rodou uma versão antiga?

Até 2026-11-30 o script também instalava o Clipboard Indicator (histórico da área de transferência em Super+V), o app Extensões, o Starship e o Ghostty. Eles saíram por segurança ([`docs/seguranca.md`](docs/seguranca.md) explica por quê). O `setup-ubuntu.sh` avisa se eles ainda estão aí, e este script os remove, só os que o setup instalou:

```bash
./remover-dependencias.sh --simular          # mostra o que encontrou, sem mudar nada
./remover-dependencias.sh                    # mostra, pede confirmação e remove
./setup-ubuntu.sh --paleta azul              # depois: vidro na versão fixa e o prompt só com o Bash
```

O histórico da área de transferência que o Clipboard Indicator gravava em texto puro só é apagado com uma confirmação à parte (ou com `--apagar-historico`). Se você copiou senhas com ele ativo, considere trocá-las.

## Backup e restauração

Cada execução cria uma pasta em `~/setup-ubuntu-backup/` com o estado de antes, e `~/setup-ubuntu-backup/original` aponta para o primeiro backup. O `--restore` devolve as configurações do GNOME e os arquivos que o script criou ou mudou ao estado do backup, e remove as extensões que ele instalou. Os pacotes ficam instalados: o script só mostra o `sudo apt remove …` para você rodar se quiser.

Atenção: o restore troca seções inteiras das configurações do GNOME, então ajustes que você fez à mão depois do script nessas seções (por exemplo, um app fixado na dock) também são desfeitos. Os detalhes estão em [`docs/backup-e-restauracao.md`](docs/backup-e-restauracao.md).

## Documentação

Os detalhes ficam em [`docs/`](docs/README.md): cada etapa, todas as opções, backup e restauração, a arquitetura do script, a segurança, os testes, as decisões tomadas e o roadmap.

## Como contribuir

O repositório é público e contribuições são bem-vindas: correções, paletas novas, ideias do [roadmap](docs/roadmap.md). Toda mudança passa por duas branches:

| Branch | Papel |
|---|---|
| `deploy` | onde as mudanças entram e são testadas. Recebe os pull requests |
| `main` | a versão estável, a que o `git clone` traz. Só recebe a `deploy`, depois de os testes passarem |

O caminho de uma mudança:

1. **Parta da `deploy`**, num fork se você não tem acesso de escrita ao repositório:
   ```bash
   git fetch origin
   git switch --no-track -c minha-mudanca origin/deploy   # o primeiro push: git push -u origin minha-mudanca
   ```
2. **Faça a mudança com a documentação junto**, em português do Brasil. O que mudar no comportamento vai para [`docs/`](docs/README.md) e, se mudar o uso, para este README. As regras do código estão em [`docs/arquitetura.md`](docs/arquitetura.md) e [`docs/seguranca.md`](docs/seguranca.md). As principais: nada de dependência que se atualize sozinha (pacotes só do APT oficial; extensão da loja só com versão e SHA-256 fixos), nada de PPA nem `curl | sh`, e o script nunca roda como root.
3. **Rode os testes** (ver [`docs/testes.md`](docs/testes.md)). Eles usam um HOME falso e um D-Bus só deles, então não mexem na sua sessão:
   ```bash
   tests/executar.sh                  # o grupo integracao precisa do GNOME; sem ele, é pulado
   ```
   Uma mudança de comportamento vem com um teste que falharia sem ela.
4. **Abra o pull request para a `deploy`**, nunca para a `main`. Diga o que mudou e como você testou (e se testou numa VM com Ubuntu 26.04: o script muda o desktop de verdade). Os testes rodam no GitHub, e o PR só entra com eles passando.
5. **O merge na `deploy`** dispara os testes de novo, agora com tudo o que já entrou junto.
6. **A `deploy` vai para a `main`** por um pull request da `deploy` para a `main`, aberto por quem mantém o projeto quando a `deploy` está verde e as mudanças visuais foram vistas numa VM. As duas branches são protegidas no GitHub: só aceitam pull request com os testes passando, e a `main` recusa um PR que não venha da `deploy`. O merge é um *merge commit* (sem squash nem rebase), e em seguida a `deploy` é avançada até a `main`, para as duas seguirem com o mesmo histórico:
   ```bash
   git fetch origin && git switch deploy && git merge --ff-only origin/main && git push origin deploy
   ```
