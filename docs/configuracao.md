# Configuração

## Parâmetros

| Parâmetro | Efeito |
|---|---|
| *(nenhum)* | aplica tudo. Se uma execução anterior usou `--paleta`, a paleta dela continua no que o script gera por inteiro (terminal, prompt e vidro); destaque, tema GTK e papel de parede ficam como estão. Sem paleta anterior, nada de cores |
| `--paleta NOME` | aplica também a paleta: destaque do GNOME, tema GTK, terminal, prompt do Starship, tom do vidro e o wallpaper dela (na `neutro`, um para cada modo). A paleta fica lembrada para as próximas execuções |
| `--sem-paleta` | esquece a paleta lembrada e tira as cores dela do terminal (tema do Ghostty, paleta `setup-*` e modo fixo do Ptyxis), do prompt (sai o Starship) e do vidro. Destaque, tema GTK e papel de parede ficam como estão |
| `--escuro`, `--claro` | troca o modo do sistema (`color-scheme`), com ou sem paleta; com paleta, escolhe a variante dela. Sem nenhum dos dois, o modo atual é mantido e a paleta usa a variante dele |
| `--listar-paletas` | mostra os nomes, uma amostra das cores (num terminal com cor), o wallpaper de cada paleta (os dois, na `neutro`) e a paleta lembrada |
| `--restore [DIR]` | volta a um backup (padrão: o primeiro) |
| `--help` | mostra o uso |

Paletas disponíveis: `amarelo`, `azul`, `ciano`, `neutro`, `verde` e `vermelho`, tiradas dos wallpapers de `wlppr/`. A `neutro` (preto e branco) vem de um par, `wallpaper_ubuntu_8k_neutro_escuro.png` e `…_claro.png`: o escuro vai em `picture-uri-dark` e o claro em `picture-uri`, e o GNOME mostra o do modo atual. Nas outras, o mesmo wallpaper vai nas duas chaves. Um nome que não existe, ou `--paleta` junto com `--sem-paleta`, faz o script parar antes de alterar qualquer coisa.

```bash
./setup-ubuntu.sh --paleta azul               # paleta azul no modo atual do sistema
./setup-ubuntu.sh --paleta verde --claro      # variante clara, e o sistema no modo claro
DOCK_ICON_SIZE=36 ./setup-ubuntu.sh           # muda a dock e mantém a paleta verde
./setup-ubuntu.sh --escuro                    # só o modo escuro (a paleta lembrada passa para a variante escura)
./setup-ubuntu.sh --sem-paleta                # terminal, prompt e vidro sem as cores da paleta
```

### A paleta lembrada

O nome da última paleta aplicada fica em `~/.config/setup-ubuntu/paleta`. Esse é o único estado que o script guarda entre execuções (as variáveis de ambiente abaixo não são salvas). O arquivo entra no backup como qualquer arquivo gerado, então o `--restore` o desfaz.

Sem `--paleta`, a paleta lembrada vale só no que o script **regenera a cada execução**: o tema do terminal, o prompt e os pipelines do vidro. Sem ela, esses arquivos sairiam sem cor e destoariam do resto. O destaque, o tema GTK e o papel de parede são configurações do sistema: só um `--paleta` explícito os grava, então uma mudança que você fez depois no app Configurações continua valendo. (Com a `neutro`, o papel de parede acompanha a troca de modo mesmo assim, porque o script já gravou os dois e quem escolhe entre eles é o GNOME.) O modo segue a regra de sempre (o de `--escuro`/`--claro` ou o atual do sistema), por isso rodar de novo depois de trocar o modo no GNOME também acerta as cores do terminal e do prompt.

Se a paleta lembrada deixar de existir (um wallpaper saiu de `wlppr/`), o script avisa, segue sem paleta e apaga o registro.

## Variáveis de ambiente

As outras opções são variáveis de ambiente com valor padrão definido no topo do script:

```bash
ACCENT=purple DOCK_ICON_SIZE=36 ./setup-ubuntu.sh
TERMINAL_APP=ptyxis GLASS_TINT=#06b6d4 ./setup-ubuntu.sh --paleta ciano
PROMPT_USER_COLOR=#2563eb ./setup-ubuntu.sh --paleta azul   # a variável vence a paleta
DOCK_PEEK_MS=0 ./setup-ubuntu.sh      # desliga e remove a extensão dock-peek
```

> As variáveis **não ficam salvas** em lugar nenhum. Se você rodar o script de novo sem elas, os valores padrão são reaplicados.

**Prioridade:** variável de ambiente > paleta > nada. A paleta só preenche `GLASS_TINT` e `PROMPT_*` quando eles vêm vazios, e `ACCENT` só quando foi pedida com `--paleta`. Sem paleta, as `PROMPT_*` não têm efeito (o prompt não é configurado) e geram um aviso.

## Referência

| Variável | Padrão | Valores | Efeito |
|---|---|---|---|
| `TERMINAL_APP` | `auto` | `auto` \| `ghostty` \| `ptyxis` | `auto` instala o Ghostty e usa ele se a instalação der certo; senão, Ptyxis |
| `ACCENT` | *(vazio)* | `blue teal green yellow orange red pink purple slate brown` | cor de destaque nativa e variante Yaru do GTK3 e dos ícones; vazio = a da paleta pedida com `--paleta` (a de matiz mais próxima da primária) ou, sem ela, não muda |
| `UI_FONT` | `Inter 11` | `"Família Tamanho"` | interface, documentos e títulos de janela (em negrito) |
| `MONO_FONT` | `Hack 11` | `"Família Tamanho"` | monoespaçada do sistema e do terminal |
| `PROMPT_COLOR` | *(da paleta)* | `#rrggbb` | `$` do prompt e cursor do terminal (primária); só com paleta |
| `PROMPT_USER_COLOR` | *(da paleta)* | `#rrggbb` | `usuário@máquina` no prompt (secundária); só com paleta |
| `PROMPT_DIR_COLOR` | *(da paleta)* | `#rrggbb` | pasta atual no prompt (a primária mais clara; no modo claro, mais escura); só com paleta |
| `PROMPT_BRANCH_COLOR` | *(da paleta)* | `#rrggbb` | branch do git no prompt (acento); só com paleta |
| `TERMINAL_OPACITY` | `0.88` | `0`–`1` | opacidade do fundo do terminal |
| `TERMINAL_BLUR` | `1` | `1` \| outro | `1` liga o blur atrás da janela do terminal (Blur my Shell › Aplicativos) |
| `DOCK_ICON_SIZE` | `40` | pixels | tamanho dos ícones da dock (máximo: só diminuem se não couberem na tela) |
| `GLASS_BLUR` | `10` | `0`–`48` | desfoque do vidro da barra de cima, da dock e das pastas de apps (`0` = transparente, `48` = fosco) |
| `GLASS_TINT` | *(vazio)* | vazio \| `#rrggbb` | tom desse vidro; vazio = a primária da variante escura da paleta (a mesma nos dois modos; na `neutro`, grafite no escuro e branco no claro) ou, sem paleta, só um véu branco leve |
| `DOCK_PEEK_MS` | `1500` | ms | por quanto tempo a dock aparece ao trocar de área (`0` desliga) |
| `NIGHT_LIGHT_TEMP` | `3500` | Kelvin | temperatura da luz noturna (o padrão do GNOME, 2700, é bem alaranjado) |
| `USE_LOCATION` | `1` | `1` \| outro | `1` liga a localização com precisão de cidade, para calcular o pôr do sol |
| `CLIPBOARD_KEY` | `<Super>v` | atalho do GNOME | abre o histórico da área de transferência |
| `SETUP_PYTHON` | `/usr/bin/python3` | caminho | Python usado nos trechos com Gio (precisa do `python3-gi`) |

As `PROMPT_*` já se chamaram `CYAN`, `CYAN_USER`, `CYAN_LIGHT` e `CYAN_BRANCH`, do tempo em que o prompt era sempre ciano. Os nomes antigos ainda funcionam, mas geram um aviso.

## Validação

Validadas no `preflight` (o script para se o valor for inválido): `TERMINAL_APP`, `ACCENT`, `DOCK_PEEK_MS`, `GLASS_BLUR`, `GLASS_TINT` e, com paleta, `PROMPT_COLOR`, `PROMPT_USER_COLOR`, `PROMPT_DIR_COLOR`, `PROMPT_BRANCH_COLOR`. O nome da paleta e as combinações `--escuro --claro` e `--paleta --sem-paleta` são conferidos antes, em `main`.

Ainda **sem validação**: `UI_FONT`/`MONO_FONT` (o tamanho é tirado do que vem depois do último espaço), `TERMINAL_OPACITY`, `DOCK_ICON_SIZE`, `NIGHT_LIGHT_TEMP`, `TERMINAL_BLUR`, `USE_LOCATION`, `CLIPBOARD_KEY`. Está anotado no [roadmap](roadmap.md).

## Adicionando uma opção

1. Declare a opção no bloco `# --- Opções ---` com `: "${NOME:=padrão}"` e um comentário curto.
2. Valide o valor no `preflight` se um valor errado puder quebrar alguma coisa.
3. Documente aqui na tabela.
