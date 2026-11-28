# Configuração

## Parâmetros

| Parâmetro | Efeito |
|---|---|
| *(nenhum)* | aplica tudo **menos cores e papel de parede**: destaque, tema GTK, tema do terminal e prompt ficam como estão |
| `--paleta NOME` | aplica também a paleta: destaque do GNOME, tema GTK, terminal, prompt do Starship, tom do vidro e o wallpaper dela |
| `--escuro`, `--claro` | troca o modo do sistema (`color-scheme`), com ou sem `--paleta`; com paleta, escolhe a variante dela. Sem nenhum dos dois, o modo atual é mantido e a paleta usa a variante dele |
| `--listar-paletas` | mostra os nomes, uma amostra das cores (num terminal com cor) e o wallpaper de cada paleta |
| `--restore [DIR]` | volta a um backup (padrão: o primeiro) |
| `--help` | mostra o uso |

Paletas disponíveis: `amarelo`, `azul`, `ciano`, `verde` e `vermelho`, uma por wallpaper de `wlppr/`. Um nome que não existe faz o script parar antes de alterar qualquer coisa.

```bash
./setup-ubuntu.sh --paleta azul               # paleta azul no modo atual do sistema
./setup-ubuntu.sh --paleta verde --claro      # variante clara, e o sistema no modo claro
./setup-ubuntu.sh --escuro                    # só o modo escuro, sem cores
```

## Variáveis de ambiente

As outras opções são variáveis de ambiente com valor padrão definido no topo do script:

```bash
ACCENT=purple DOCK_ICON_SIZE=36 ./setup-ubuntu.sh
TERMINAL_APP=ptyxis GLASS_TINT=#06b6d4 ./setup-ubuntu.sh --paleta ciano
CYAN_USER=#2563eb ./setup-ubuntu.sh --paleta azul   # a variável vence a paleta
DOCK_PEEK_MS=0 ./setup-ubuntu.sh      # desliga e remove a extensão dock-peek
```

> As opções **não ficam salvas** em lugar nenhum. Se você rodar o script de novo sem elas, os valores padrão são reaplicados.

**Prioridade:** variável de ambiente > paleta > nada. A paleta só preenche `ACCENT`, `GLASS_TINT` e `CYAN*` quando eles vêm vazios. Sem `--paleta`, as `CYAN*` não têm efeito (o prompt não é configurado) e geram um aviso.

## Referência

| Variável | Padrão | Valores | Efeito |
|---|---|---|---|
| `TERMINAL_APP` | `auto` | `auto` \| `ghostty` \| `ptyxis` | `auto` instala o Ghostty e usa ele se a instalação der certo; senão, Ptyxis |
| `ACCENT` | *(vazio)* | `blue teal green yellow orange red pink purple slate brown` | cor de destaque nativa e variante Yaru do GTK3 e dos ícones; vazio = a da paleta (a de matiz mais próxima da primária) ou, sem paleta, não muda |
| `UI_FONT` | `Inter 11` | `"Família Tamanho"` | interface, documentos e títulos de janela (em negrito) |
| `MONO_FONT` | `Hack 11` | `"Família Tamanho"` | monoespaçada do sistema e do terminal |
| `CYAN` | *(da paleta)* | `#rrggbb` | `$` do prompt e cursor (primária); só com `--paleta` |
| `CYAN_USER` | *(da paleta)* | `#rrggbb` | `usuário@máquina` no prompt (secundária); só com `--paleta` |
| `CYAN_LIGHT` | *(da paleta)* | `#rrggbb` | pasta atual no prompt; só com `--paleta` |
| `CYAN_BRANCH` | *(da paleta)* | `#rrggbb` | branch do git no prompt (acento); só com `--paleta` |
| `TERMINAL_OPACITY` | `0.88` | `0`–`1` | opacidade do fundo do terminal |
| `TERMINAL_BLUR` | `1` | `1` \| outro | `1` liga o blur atrás da janela do terminal (Blur my Shell › Aplicativos) |
| `DOCK_ICON_SIZE` | `40` | pixels | tamanho dos ícones da dock |
| `GLASS_BLUR` | `10` | `0`–`48` | desfoque do vidro da dock e do painel (`0` = transparente, `48` = fosco) |
| `GLASS_TINT` | *(vazio)* | vazio \| `#rrggbb` | tom aplicado ao vidro da dock e do painel; vazio = a primária da paleta ou, sem paleta, só o véu branco leve |
| `DOCK_PEEK_MS` | `1500` | ms | por quanto tempo a dock aparece ao trocar de área (`0` desliga) |
| `NIGHT_LIGHT_TEMP` | `3500` | Kelvin | temperatura da luz noturna (o padrão do GNOME, 2700, é bem alaranjado) |
| `USE_LOCATION` | `1` | `1` \| outro | `1` liga a localização com precisão de cidade, para calcular o pôr do sol |
| `CLIPBOARD_KEY` | `<Super>v` | atalho do GNOME | abre o histórico da área de transferência |
| `SETUP_PYTHON` | `/usr/bin/python3` | caminho | Python usado nos trechos com Gio (precisa do `python3-gi`) |

## Validação

Validadas no `preflight` (o script para se o valor for inválido): `TERMINAL_APP`, `ACCENT`, `DOCK_PEEK_MS`, `GLASS_BLUR`, `GLASS_TINT` e, com `--paleta`, `CYAN`, `CYAN_USER`, `CYAN_LIGHT`, `CYAN_BRANCH`. O nome da paleta e a combinação `--escuro --claro` são conferidos antes, em `main`.

Ainda **sem validação**: `UI_FONT`/`MONO_FONT` (o tamanho é tirado do que vem depois do último espaço), `TERMINAL_OPACITY`, `DOCK_ICON_SIZE`, `NIGHT_LIGHT_TEMP`, `TERMINAL_BLUR`, `USE_LOCATION`, `CLIPBOARD_KEY`. Está anotado no [roadmap](roadmap.md).

## Adicionando uma opção

1. Declare a opção no bloco `# --- Opções ---` com `: "${NOME:=padrão}"` e um comentário curto.
2. Valide o valor no `preflight` se um valor errado puder quebrar alguma coisa.
3. Documente aqui na tabela.
