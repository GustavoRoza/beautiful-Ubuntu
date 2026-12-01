# Integridade das paletas: o bloco gerado no script bate com os wallpapers de wlppr/, cada paleta
# tem dados válidos nos dois modos e todo wallpaper pertence a uma paleta.
# shellcheck shell=bash

teste_bloco_das_paletas_em_dia_com_os_wallpapers() {
  requer "Pillow (python3-pil)" python3 -I -c 'import PIL'
  local gerado atual
  gerado=$(python3 -I "$RAIZ/tools/extrair-paletas.py" --bash 2>/dev/null | sed -n '/^# >>> paletas/,/^# <<< paletas <<</p')
  atual=$(sed -n '/^# >>> paletas/,/^# <<< paletas <<</p' "$RAIZ/setup-ubuntu.sh")
  [[ -n $gerado ]] || falha "tools/extrair-paletas.py --bash não gerou o bloco"
  [[ $gerado == "$atual" ]] ||
    falha "o bloco de paletas do script não bate com wlppr/ (foi editado à mão, ou faltou rodar tools/extrair-paletas.py --atualizar):\n$(diff <(echo "$atual") <(echo "$gerado") | head -n 20)"
}

teste_cada_paleta_tem_dados_validos_nos_dois_modos() {
  novo_home; carregar
  local nome modo v c
  (( ${#PALETAS[@]} > 0 )) || falha "nenhuma paleta em PALETAS"
  for nome in "${PALETAS[@]}"; do
    for modo in escuro claro; do
      P_ANSI=()
      paleta_dados "$nome" "$modo" || falha "paleta_dados $nome $modo falhou"
      for v in P_FUNDO P_SUPERFICIE P_PRIMARIA P_SECUNDARIA P_ACENTO P_TEXTO P_PASTA P_VIDRO; do
        [[ ${!v:-} =~ ^#[0-9a-f]{6}$ ]] || falha "$nome/$modo: $v não é #rrggbb (${!v:-vazia})"
      done
      igual 16 "${#P_ANSI[@]}" "$nome/$modo: devia ter 16 cores ANSI"
      for c in "${P_ANSI[@]}"; do
        [[ $c =~ ^#[0-9a-f]{6}$ ]] || falha "$nome/$modo: cor ANSI inválida: $c"
      done
      yaru_variant "$P_ACCENT" >/dev/null || falha "$nome/$modo: destaque inválido: $P_ACCENT"
      for v in P_WALLPAPER_ESCURO P_WALLPAPER_CLARO; do
        [[ -f $RAIZ/wlppr/${!v} ]] || falha "$nome/$modo: $v não existe em wlppr/: ${!v}"
      done
    done
  done
  if paleta_dados nao-existe escuro 2>/dev/null; then falha "paleta_dados devia falhar com um nome que não existe"; fi
}

teste_todo_wallpaper_pertence_a_uma_paleta() {
  novo_home; carregar
  local usados=() nome w
  for nome in "${PALETAS[@]}"; do
    paleta_dados "$nome" escuro
    usados+=("$P_WALLPAPER_ESCURO" "$P_WALLPAPER_CLARO")
  done
  for w in "$RAIZ"/wlppr/*; do
    [[ " ${usados[*]} " == *" ${w##*/} "* ]] || falha "wlppr/${w##*/} não pertence a nenhuma paleta (rode tools/extrair-paletas.py --atualizar)"
  done
}

teste_listar_paletas_mostra_todas() {
  novo_home; carregar
  local saida nome
  saida=$(HOME=$HOME "$RAIZ/setup-ubuntu.sh" --listar-paletas) || falha "--listar-paletas saiu com erro"
  for nome in "${PALETAS[@]}"; do contem "$saida" "$nome" "--listar-paletas não mostra a paleta"; done
}
