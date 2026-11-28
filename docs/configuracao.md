# Configuração

Toda opção é uma variável de ambiente com valor padrão definido no topo do script:

```bash
ACCENT=purple DOCK_ICON_SIZE=36 ./setup-ubuntu.sh
TERMINAL_APP=ptyxis GLASS_TINT=#06b6d4 ./setup-ubuntu.sh
DOCK_PEEK_MS=0 ./setup-ubuntu.sh      # desliga e remove a extensão dock-peek
```

> As opções **não ficam salvas** em lugar nenhum. Se você rodar o script de novo sem elas, os valores padrão são reaplicados.

## Referência

| Variável | Padrão | Valores | Efeito |
|---|---|---|---|
| `TERMINAL_APP` | `auto` | `auto` \| `ghostty` \| `ptyxis` | `auto` instala o Ghostty e usa ele se a instalação der certo; senão, Ptyxis |
| `ACCENT` | `teal` | `blue teal green yellow orange red pink purple slate brown` | cor de destaque nativa e variante Yaru do GTK3 e dos ícones |
| `UI_FONT` | `Inter 11` | `"Família Tamanho"` | interface, documentos e títulos de janela (em negrito) |
| `MONO_FONT` | `Hack 11` | `"Família Tamanho"` | monoespaçada do sistema e do terminal |
| `CYAN` | `#67e8f9` | `#rrggbb` | `$` do prompt, cursor e ciano do terminal (cor 6) |
| `CYAN_USER` | `#2563eb` | `#rrggbb` | `usuário@máquina` no prompt |
| `CYAN_LIGHT` | `#a5f3fc` | `#rrggbb` | pasta atual no prompt e ciano claro do terminal (cor 14) |
| `CYAN_BRANCH` | `#39ff14` | `#rrggbb` | branch do git no prompt |
| `TERMINAL_OPACITY` | `0.88` | `0`–`1` | opacidade do fundo do terminal |
| `TERMINAL_BLUR` | `1` | `1` \| outro | `1` liga o blur atrás da janela do terminal (Blur my Shell › Aplicativos) |
| `DOCK_ICON_SIZE` | `40` | pixels | tamanho dos ícones da dock |
| `GLASS_BLUR` | `10` | `0`–`48` | desfoque do vidro da dock e do painel (`0` = transparente, `48` = fosco) |
| `GLASS_TINT` | *(vazio)* | vazio \| `#rrggbb` | tom aplicado ao vidro da dock e do painel; vazio = só o véu branco leve |
| `DOCK_PEEK_MS` | `1500` | ms | por quanto tempo a dock aparece ao trocar de área (`0` desliga) |
| `NIGHT_LIGHT_TEMP` | `3500` | Kelvin | temperatura da luz noturna (o padrão do GNOME, 2700, é bem alaranjado) |
| `USE_LOCATION` | `1` | `1` \| outro | `1` liga a localização com precisão de cidade, para calcular o pôr do sol |
| `CLIPBOARD_KEY` | `<Super>v` | atalho do GNOME | abre o histórico da área de transferência |
| `SETUP_PYTHON` | `/usr/bin/python3` | caminho | Python usado nos trechos com Gio (precisa do `python3-gi`) |

## Validação

Validadas no `preflight` (o script para se o valor for inválido): `TERMINAL_APP`, `ACCENT`, `DOCK_PEEK_MS`, `GLASS_BLUR`, `GLASS_TINT`, `CYAN`, `CYAN_USER`, `CYAN_LIGHT`, `CYAN_BRANCH`.

Ainda **sem validação**: `UI_FONT`/`MONO_FONT` (o tamanho é tirado do que vem depois do último espaço), `TERMINAL_OPACITY`, `DOCK_ICON_SIZE`, `NIGHT_LIGHT_TEMP`, `TERMINAL_BLUR`, `USE_LOCATION`, `CLIPBOARD_KEY`. Está anotado no [roadmap](roadmap.md).

## Adicionando uma opção

1. Declare a opção no bloco `# --- Opções ---` com `: "${NOME:=padrão}"` e um comentário curto.
2. Valide o valor no `preflight` se um valor errado puder quebrar alguma coisa.
3. Documente aqui na tabela.
