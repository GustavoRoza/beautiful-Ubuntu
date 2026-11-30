#!/usr/bin/env python3
"""Extrai de cada wallpaper de wlppr/ uma paleta de cinco cores para o setup-ubuntu.sh.

Um par NOME_escuro.png + NOME_claro.png vira uma paleta só, com uma imagem para cada modo
(o GNOME troca o papel de parede junto com o modo). Uma imagem sem cor vira a paleta neutro,
em tons de cinza.

  tools/extrair-paletas.py                   mostra as paletas e o contraste de cada cor
  tools/extrair-paletas.py --previa p.html   gera também uma prévia em HTML
  tools/extrair-paletas.py --detalhes        mostra também os grupos do k-means de cada imagem
  tools/extrair-paletas.py --atualizar       grava as paletas no setup-ubuntu.sh
  tools/extrair-paletas.py --bash            imprime só o bloco que vai para o script
  tools/extrair-paletas.py PASTA ...         usa outra pasta de wallpapers (padrão: wlppr/)

Precisa do Pillow (sudo apt install python3-pil). O setup-ubuntu.sh recebe as cores prontas
e não depende dele.
"""
from __future__ import annotations

import argparse
import base64
import html
import io
import math
import random
import shlex
import sys
from dataclasses import dataclass, field, replace
from pathlib import Path

try:
    from PIL import Image
except ImportError:
    sys.exit("Precisa do Pillow: sudo apt install python3-pil")

RAIZ = Path(__file__).resolve().parent.parent
SCRIPT = RAIZ / "setup-ubuntu.sh"
INICIO = "# >>> paletas (geradas por tools/extrair-paletas.py; não edite à mão) >>>"
FIM = "# <<< paletas <<<"

TEXTO, NEGRITO = 4.5, 3.0  # contraste mínimo sobre o fundo: texto normal e prompt em negrito
K = 16                     # grupos do k-means; sobra espaço para as manchas pequenas e vivas

# Imagem sem cor: menos de 1% dos pixels com croma de 0,03 ou mais (uma marca d'água não conta)
CINZA, SEM_COR = 0.03, 0.01

# Paleta neutra: os papéis saem da luminosidade, sem matiz. (L no modo escuro, L no modo claro)
NEUTRA = {"primaria": (0.97, 0.20), "secundaria": (0.76, 0.48), "acento": (0.68, 0.52),
          "pasta": (0.90, 0.32), "texto": (0.92, 0.27),
          "vidro": (0.30, 1.0)}  # grafite no escuro, leitoso no claro

# Matiz em OKLCH → nome da paleta (limite superior de cada faixa)
NOMES = [(45, "vermelho"), (75, "laranja"), (125, "amarelo"), (175, "verde"), (225, "ciano"),
         (275, "azul"), (310, "roxo"), (350, "magenta"), (360, "vermelho")]

# Cores de destaque do GNOME (libadwaita); a paleta usa a de matiz mais próxima da primária
DESTAQUES = {"blue": "#3584e4", "teal": "#2190a4", "green": "#3a944a", "yellow": "#c88800",
             "orange": "#ed5b00", "red": "#e62d42", "pink": "#d56199", "purple": "#9141ac",
             "slate": "#6f8396"}

# Cores ANSI 1–6: matiz, croma e luminosidade (normal, brilhante) da paleta ciano original e a
# faixa de matiz em que uma cor da paleta pode tomar o lugar delas. Vermelho e verde têm faixas
# estreitas para continuarem reconhecíveis como erro e sucesso.
ANSI = {
    1: ("vermelho", 17.7, 0.157, 0.70, 0.77, (10, 40)),
    2: ("verde", 165.4, 0.138, 0.79, 0.87, (130, 170)),
    3: ("amarelo", 82.0, 0.098, 0.83, 0.89, (55, 105)),
    4: ("azul", 248.5, 0.133, 0.72, 0.80, (230, 290)),
    5: ("magenta", 304.7, 0.122, 0.77, 0.84, (290, 355)),
    6: ("ciano", 207.1, 0.115, 0.86, 0.92, (175, 230)),
}


# --- Cor ---

def _linear(c: float) -> float:
    c /= 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _srgb(c: float) -> int:
    c = 12.92 * c if c <= 0.0031308 else 1.055 * max(c, 0.0) ** (1 / 2.4) - 0.055
    return round(min(max(c, 0.0), 1.0) * 255)


def _oklab(r: float, g: float, b: float) -> tuple[float, float, float]:
    r, g, b = _linear(r), _linear(g), _linear(b)
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def _linear_de_oklab(L: float, a: float, b: float) -> tuple[float, float, float]:
    l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)


@dataclass(frozen=True)
class Cor:
    """Cor em OKLCH. hex() reduz o croma até a cor caber no sRGB, sem mexer em L e na matiz."""
    L: float
    C: float
    h: float

    @classmethod
    def de_lab(cls, L: float, a: float, b: float) -> Cor:
        return cls(L, math.hypot(a, b), math.degrees(math.atan2(b, a)) % 360)

    @classmethod
    def de_hex(cls, x: str) -> Cor:
        return cls.de_lab(*_oklab(*(int(x[i:i + 2], 16) for i in (1, 3, 5))))

    def com(self, **mudancas: float) -> Cor:
        return replace(self, **mudancas)

    def _rgb(self, C: float) -> tuple[float, float, float]:
        h = math.radians(self.h)
        return _linear_de_oklab(min(max(self.L, 0.0), 1.0), C * math.cos(h), C * math.sin(h))

    def hex(self) -> str:
        def cabe(C: float) -> bool:
            return all(-1e-4 <= v <= 1 + 1e-4 for v in self._rgb(C))
        C = self.C
        if not cabe(C):
            baixo, alto = 0.0, C
            for _ in range(30):
                meio = (baixo + alto) / 2
                baixo, alto = (meio, alto) if cabe(meio) else (baixo, meio)
            C = baixo
        return "#%02x%02x%02x" % tuple(_srgb(v) for v in self._rgb(C))


def luminancia(x: str) -> float:
    r, g, b = (_linear(int(x[i:i + 2], 16)) for i in (1, 3, 5))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contraste(a: str, b: str) -> float:
    la, lb = luminancia(a), luminancia(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def clarear(cor: Cor, fundo: str, minimo: float) -> Cor:
    """Sobe a luminosidade em OKLCH, mantendo a matiz, até o contraste chegar ao mínimo."""
    while contraste(cor.hex(), fundo) < minimo and cor.L < 1:
        cor = cor.com(L=cor.L + 0.005)
    return cor


def escurecer(cor: Cor, fundo: str, minimo: float) -> Cor:
    """O mesmo que clarear, descendo a luminosidade (fundo claro)."""
    while contraste(cor.hex(), fundo) < minimo and cor.L > 0:
        cor = cor.com(L=cor.L - 0.005)
    return cor


def dist_matiz(a: float, b: float) -> float:
    d = abs(a - b) % 360
    return min(d, 360 - d)


def nome_da_matiz(h: float) -> str:
    return next(nome for limite, nome in NOMES if h < limite)


# --- Extração ---

@dataclass
class Grupo:
    cor: Cor
    fatia: float  # fração dos pixels da imagem


def amostrar(caminho: Path, lado: int = 480) -> tuple[dict, Image.Image]:
    """Reduz a imagem e junta pixels quase iguais (5 bits por canal), guardando a contagem.
    Devolve também uma miniatura de 960 px para a prévia."""
    with Image.open(caminho) as im:
        im.draft("RGB", (960, 960))  # só acelera JPEG; PNG é lido inteiro
        miniatura = im.convert("RGB")
        miniatura.thumbnail((960, 960))
    pequena = miniatura.copy()
    pequena.thumbnail((lado, lado))
    caixas: dict[tuple[int, int, int], list[int]] = {}
    dados = pequena.tobytes()
    for i in range(0, len(dados), 3):
        r, g, b = dados[i], dados[i + 1], dados[i + 2]
        c = caixas.setdefault((r >> 3, g >> 3, b >> 3), [0, 0, 0, 0])
        c[0] += 1
        c[1] += r
        c[2] += g
        c[3] += b
    return caixas, miniatura


def kmeans(pontos: list, pesos: list, k: int, semente: int = 0) -> tuple[list, list]:
    """k-means ponderado com início k-means++; a semente fixa deixa o resultado reproduzível."""
    rnd = random.Random(semente)

    def d2(p, q):
        return (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2

    centros = [pontos[max(range(len(pontos)), key=pesos.__getitem__)]]
    while len(centros) < k:
        dist = [w * min(d2(p, c) for c in centros) for p, w in zip(pontos, pesos)]
        total = sum(dist)
        if total == 0:
            break
        alvo, soma = rnd.random() * total, 0.0
        escolhido = pontos[-1]
        for p, d in zip(pontos, dist):
            soma += d
            if soma >= alvo:
                escolhido = p
                break
        centros.append(escolhido)
    grupos: list[int] = []
    for _ in range(200):
        grupos = [min(range(len(centros)), key=lambda j: d2(p, centros[j])) for p in pontos]
        somas = [[0.0, 0.0, 0.0, 0.0] for _ in centros]
        for p, w, j in zip(pontos, pesos, grupos):
            s = somas[j]
            s[0] += w * p[0]
            s[1] += w * p[1]
            s[2] += w * p[2]
            s[3] += w
        novos = [(s[0] / s[3], s[1] / s[3], s[2] / s[3]) if s[3] else c for s, c in zip(somas, centros)]
        parado = max(d2(a, b) for a, b in zip(novos, centros)) < 1e-12
        centros = novos
        if parado:
            break
    return centros, grupos


def agrupar(caminho: Path) -> tuple[list[Grupo], Image.Image]:
    caixas, miniatura = amostrar(caminho)
    pontos, pesos, contagens = [], [], []
    for n, r, g, b in caixas.values():
        pontos.append(_oklab(r / n, g / n, b / n))
        pesos.append(math.sqrt(n))  # a raiz amortece o fundo liso, que domina a contagem
        contagens.append(n)
    centros, grupos = kmeans(pontos, pesos, K)
    fatias = [0] * len(centros)
    for n, j in zip(contagens, grupos):
        fatias[j] += n
    total = sum(contagens)
    return [Grupo(Cor.de_lab(*c), f / total) for c, f in zip(centros, fatias) if f], miniatura


@dataclass
class Variante:
    """As cores de um modo (escuro ou claro), já com os ajustes de contraste."""
    modo: str
    cores: dict[str, Cor]               # papel → cor final
    texto: Cor
    pasta: Cor
    ansi: list[str]
    isentas: tuple[int, ...]            # cores ANSI que fazem papel de fundo, fora da regra de contraste
    avisos: list[str] = field(default_factory=list)
    vidro: Cor | None = None            # tom do vidro deste modo; None = a primária do modo escuro

    def hex(self, papel: str) -> str:
        return self.cores[papel].hex()


@dataclass
class Paleta:
    nome: str
    arquivo: str                        # o wallpaper do modo escuro (e do claro, se não houver par)
    miniatura: Image.Image
    grupos: list[Grupo]
    extraidas: dict[str, Cor]           # papel → cor como saiu da imagem
    escuro: Variante
    claro: Variante
    accent: str
    avisos: list[str] = field(default_factory=list)
    arquivo_claro: str = ""             # o wallpaper do modo claro, num par NOME_escuro/NOME_claro
    miniatura_claro: Image.Image | None = None
    grupos_claro: list[Grupo] = field(default_factory=list)
    neutra: bool = False                # imagem sem cor: papéis em cinza

    def variantes(self) -> tuple[Variante, Variante]:
        return self.escuro, self.claro

    def wallpaper(self, modo: str) -> str:
        return self.arquivo_claro if modo == "claro" and self.arquivo_claro else self.arquivo

    def vidro(self, v: Variante) -> str:
        """Nas paletas com cor, o vidro leva a primária escura nos dois modos: a do modo claro,
        escurecida para o contraste, ficaria apagada nele."""
        return (v.vidro or self.escuro.cores["primaria"]).hex()


PAPEIS = ("fundo", "superficie", "primaria", "secundaria", "acento")
ROTULOS = {"fundo": "fundo", "superficie": "superfície", "primaria": "primária",
           "secundaria": "secundária", "acento": "acento"}


def escolher_papeis(grupos: list[Grupo]) -> tuple[dict[str, Cor], list[str]]:
    avisos: list[str] = []
    grandes = [g for g in grupos if g.fatia >= 0.05] or grupos
    fundo = min(grandes, key=lambda g: g.cor.L)

    # Cores vivas e bem mais claras que o fundo, reunidas em famílias de matiz parecida
    vivas = [g for g in grupos if g is not fundo and g.fatia >= 0.001 and g.cor.C >= 0.06
             and g.cor.L >= fundo.cor.L + 0.15]
    familias: list[tuple[float, list[Grupo]]] = []
    for g in sorted(vivas, key=lambda g: -g.fatia):
        for semente, membros in familias:
            if dist_matiz(semente, g.cor.h) <= 25:
                membros.append(g)
                break
        else:
            familias.append((g.cor.h, [g]))
    familias.sort(key=lambda f: -sum(g.fatia for g in f[1]))

    def representante(membros: list[Grupo]) -> Grupo:
        # O tom mais saturado da família, desde que ocupe uma área visível da imagem; os
        # grupos maiores costumam ser a sombra do degradê, não a cor que dá nome à onda
        visiveis = [g for g in membros if g.fatia >= 0.02] or membros
        return max(visiveis, key=lambda g: g.cor.C)

    if familias:
        primaria = representante(familias[0][1]).cor
    else:
        primaria = Cor(0.8, 0.12, fundo.cor.h)
        avisos.append("imagem sem cores vivas: primária criada a partir da matiz do fundo")
    if len(familias) > 1:
        secundaria = representante(familias[1][1]).cor
    else:
        secundaria = primaria.com(h=(primaria.h + 45) % 360)
        avisos.append("só uma matiz viva na imagem: secundária criada girando a primária 45°")

    # Acento: entre os tons claros, o mais vivo que se afasta das outras duas na matiz.
    # Os tons médios dos degradês ficam de fora: no texto viram cores barrentas
    def nota(g: Grupo) -> float:
        d = min(dist_matiz(g.cor.h, primaria.h), dist_matiz(g.cor.h, secundaria.h))
        return g.cor.C * min(d, 60)
    resto = [g for g in vivas if g.cor not in (primaria, secundaria)]
    resto = [g for g in resto if g.cor.L >= 0.6] or resto
    if resto and nota(max(resto, key=nota)) > 0:
        acento = max(resto, key=nota).cor
    else:
        acento = primaria.com(h=(primaria.h + 180) % 360)
        avisos.append("nenhuma terceira cor viva: acento criado com a matiz oposta à primária")

    # Superfície: um tom médio-escuro entre o fundo e as cores vivas; o da matiz da primária,
    # se houver (a seleção combina com o cursor), senão o mais presente
    usadas = (fundo.cor, primaria, secundaria, acento)
    medias = [g for g in grupos if g.cor not in usadas and g.fatia >= 0.005 and g.cor.C >= 0.03
              and fundo.cor.L + 0.10 <= g.cor.L <= fundo.cor.L + 0.28]
    perto = [g for g in medias if dist_matiz(g.cor.h, primaria.h) <= 45]
    if medias:
        superficie = max(perto or medias, key=lambda g: g.fatia).cor
    else:
        f, p = fundo.cor, primaria
        mistura = [x + (y - x) * 0.3 for x, y in zip(_oklab_de(f), _oklab_de(p))]
        superficie = Cor.de_lab(*mistura)
        avisos.append("nenhum tom médio na imagem: superfície misturada do fundo com a primária")

    return {"fundo": fundo.cor, "superficie": superficie, "primaria": primaria,
            "secundaria": secundaria, "acento": acento}, avisos


def _oklab_de(c: Cor) -> tuple[float, float, float]:
    h = math.radians(c.h)
    return c.L, c.C * math.cos(h), c.C * math.sin(h)


def _ocupantes(cores: dict[str, Cor]) -> dict[int, Cor]:
    """Cada cor viva da paleta ocupa a cor ANSI cuja faixa contém a matiz dela."""
    ocupantes: dict[int, Cor] = {}
    for papel in ("primaria", "secundaria", "acento"):
        cor = cores[papel]
        if cor.C < CINZA:
            continue  # um cinza não toma o lugar de cor nenhuma
        for i, (_, _, _, _, _, (de, ate)) in ANSI.items():
            if de <= cor.h < ate and i not in ocupantes:
                ocupantes[i] = cor
                break
    return ocupantes


def ansi_escuro(cores: dict[str, Cor], texto: Cor, tingir: float = 1.0) -> list[str]:
    # tingir: quanto os cinzas (0, 7, 8, 15) puxam para a matiz do fundo; 0 na paleta neutra
    fundo = cores["fundo"]
    bg = fundo.hex()
    ansi: list[str] = [""] * 16
    ansi[0] = fundo.com(L=fundo.L + 0.06).hex()
    ansi[8] = clarear(Cor(0.55, min(fundo.C, 0.04), fundo.h), bg, TEXTO).hex()
    ansi[7] = texto.com(L=0.86).hex()
    ansi[15] = Cor(0.97, 0.011 * tingir, fundo.h).hex()
    ocupantes = _ocupantes(cores)  # as cores sem ocupante ficam com o tom da paleta ciano original
    for i, (_, h, C, Ln, Lb, _) in ANSI.items():
        if i in ocupantes:
            cor = ocupantes[i]
            normal = clarear(Cor(max(cor.L, 0.65), min(cor.C, 0.18), cor.h), bg, TEXTO)
            brilhante = normal.com(L=min(normal.L + 0.07, 0.95), C=normal.C * 0.85)
        else:
            normal = clarear(Cor(Ln, C, h), bg, TEXTO)
            brilhante = Cor(max(Lb, normal.L + 0.05), C * 0.85, h)
        ansi[i], ansi[i + 8] = normal.hex(), clarear(brilhante, bg, TEXTO).hex()
    return ansi


def ansi_claro(cores: dict[str, Cor], texto: Cor, tingir: float = 1.0) -> list[str]:
    # No fundo claro, "brilhante" é o tom mais escuro (mais contraste), e o branco
    # (7 e 15) faz papel de fundo, como o preto no modo escuro
    fundo = cores["fundo"]
    bg = fundo.hex()
    ansi: list[str] = [""] * 16
    ansi[0] = texto.com(L=0.32).hex()
    ansi[8] = escurecer(Cor(0.58, 0.025 * tingir, fundo.h), bg, TEXTO).hex()
    ansi[7] = Cor(0.84, 0.015 * tingir, fundo.h).hex()
    ansi[15] = Cor(0.93, 0.01 * tingir, fundo.h).hex()
    ocupantes = _ocupantes(cores)
    for i, (_, h, C, _, _, _) in ANSI.items():
        if i in ocupantes:
            cor = ocupantes[i]
            base = Cor(min(cor.L, 0.58), min(cor.C, 0.18), cor.h)
        else:
            base = Cor(0.58, C, h)
        normal = escurecer(base, bg, TEXTO)
        ansi[i], ansi[i + 8] = normal.hex(), escurecer(normal.com(L=normal.L - 0.06), bg, TEXTO).hex()
    return ansi


def destaque_gnome(cor: Cor) -> str:
    if cor.C < 0.05:
        return "slate"
    return min((n for n in DESTAQUES if n != "slate"),
               key=lambda n: dist_matiz(Cor.de_hex(DESTAQUES[n]).h, cor.h))


def _anotar_ajustes(v: Variante, extraidas: dict[str, Cor]) -> None:
    for papel in PAPEIS:
        if v.modo == "claro" and papel in ("fundo", "superficie"):
            continue  # fundo e superfície claros são derivados, não ajustados
        antes, depois = extraidas[papel].hex(), v.hex(papel)
        if antes != depois:
            verbo = "escurecida" if v.cores[papel].L < extraidas[papel].L else "clareada"
            v.avisos.append(f"{v.modo}: {ROTULOS[papel]} {verbo} em OKLCH: {antes} → {depois}")


def variante_escura(ext: dict[str, Cor]) -> Variante:
    cores = dict(ext)
    avisos = []
    if cores["fundo"].L > 0.25:
        cores["fundo"] = cores["fundo"].com(L=0.2, C=min(cores["fundo"].C, 0.08))
        avisos.append("escuro: fundo escurecido para servir de base ao terminal")
    bg = cores["fundo"].hex()
    texto = Cor(0.92, 0.02, cores["fundo"].h)
    for papel, minimo in (("primaria", NEGRITO), ("secundaria", NEGRITO), ("acento", TEXTO)):
        cores[papel] = clarear(cores[papel], bg, minimo)
    p = cores["primaria"]
    pasta = clarear(Cor(min(max(p.L + 0.10, 0.80), 0.93), p.C * 0.75, p.h), bg, NEGRITO)
    ansi = ansi_escuro(cores, texto)
    s = cores["superficie"]  # seleção: o texto precisa continuar legível sobre ela
    while s.L > 0 and contraste(texto.hex(), s.hex()) < TEXTO:
        s = s.com(L=s.L - 0.005)
    cores["superficie"] = s
    v = Variante("escuro", cores, texto, pasta, ansi, isentas=(0,), avisos=avisos)
    _anotar_ajustes(v, ext)
    return v


def variante_clara(ext: dict[str, Cor], fundo: Cor | None = None) -> Variante:
    """Fundo quase branco (o do wallpaper claro, num par; senão, um com a matiz do fundo escuro);
    as cores vivas escurecem até o contraste."""
    f = ext["fundo"]
    if fundo is None:
        fundo = Cor(0.975, min(f.C * 0.15, 0.012), f.h)
    else:
        fundo = fundo.com(L=max(fundo.L, 0.93), C=min(fundo.C, 0.02))
    cores = {"fundo": fundo}
    bg = cores["fundo"].hex()
    texto = Cor(0.27, min(f.C * 0.35, 0.04), f.h)
    for papel, minimo in (("primaria", NEGRITO), ("secundaria", NEGRITO), ("acento", TEXTO)):
        cores[papel] = escurecer(ext[papel], bg, minimo)
    p = cores["primaria"]
    pasta = escurecer(Cor(p.L - 0.10, p.C * 0.8, p.h), bg, NEGRITO)
    s = ext["superficie"]
    s = Cor(0.88, min(s.C, 0.07), s.h)
    while s.L < 1 and contraste(texto.hex(), s.hex()) < TEXTO:
        s = s.com(L=s.L + 0.005)
    cores["superficie"] = s
    v = Variante("claro", cores, texto, pasta, ansi_claro(cores, texto), isentas=(7, 15))
    _anotar_ajustes(v, ext)
    return v


def variante_neutra(modo: str, fundo: Cor) -> Variante:
    """Imagem sem cor: cinzas pela luminosidade (NEUTRA), com o contraste conferido. As cores ANSI
    ficam com os tons de referência, para erro e sucesso continuarem vermelho e verde."""
    escuro = modo == "escuro"
    i = 0 if escuro else 1
    ajustar = clarear if escuro else escurecer

    def cinza(papel: str) -> Cor:
        return Cor(NEUTRA[papel][i], 0.0, 0.0)

    f = Cor(min(fundo.L, 0.25) if escuro else max(fundo.L, 0.93), 0.0, 0.0)
    bg = f.hex()
    cores = {"fundo": f}
    for papel, minimo in (("primaria", NEGRITO), ("secundaria", NEGRITO), ("acento", TEXTO)):
        cores[papel] = ajustar(cinza(papel), bg, minimo)
    texto = ajustar(cinza("texto"), bg, TEXTO)
    pasta = ajustar(cinza("pasta"), bg, NEGRITO)
    # Seleção: um degrau de cinza a partir do fundo, com o texto legível sobre ela
    s, passo = (Cor(f.L + 0.18, 0.0, 0.0), -0.005) if escuro else (Cor(0.86, 0.0, 0.0), 0.005)
    while 0 < s.L < 1 and contraste(texto.hex(), s.hex()) < TEXTO:
        s = s.com(L=s.L + passo)
    cores["superficie"] = s
    ansi = (ansi_escuro if escuro else ansi_claro)(cores, texto, tingir=0.0)
    return Variante(modo, cores, texto, pasta, ansi, isentas=(0,) if escuro else (7, 15), vidro=cinza("vidro"))


def sem_cor(grupos: list[Grupo]) -> bool:
    return sum(g.fatia for g in grupos if g.cor.C >= CINZA) < SEM_COR


def fundo_do_claro(grupos: list[Grupo]) -> Cor:
    """O fundo de um wallpaper claro: o tom mais claro entre os que ocupam boa parte da imagem."""
    grandes = [g for g in grupos if g.fatia >= 0.05] or grupos
    return max(grandes, key=lambda g: g.cor.L).cor


def extrair(caminho: Path, caminho_claro: Path | None = None) -> Paleta:
    """caminho é o wallpaper escuro (ou o único); caminho_claro, o do modo claro num par."""
    grupos, miniatura = agrupar(caminho)
    grupos_claro, miniatura_claro, fundo_claro = [], None, None
    if caminho_claro:
        grupos_claro, miniatura_claro = agrupar(caminho_claro)
        fundo_claro = fundo_do_claro(grupos_claro)
    neutra = sem_cor(grupos)
    if neutra:
        grandes = [g for g in grupos if g.fatia >= 0.05] or grupos
        fundo = min(grandes, key=lambda g: g.cor.L).cor
        escuro = variante_neutra("escuro", fundo)
        claro = variante_neutra("claro", fundo_claro or Cor(0.975, 0.0, 0.0))
        extraidas = {"fundo": fundo, **{p: escuro.cores[p] for p in PAPEIS if p != "fundo"}}
        nome, avisos = "neutro", ["imagem sem cor: paleta neutra, em cinzas pela luminosidade"]
    else:
        extraidas, avisos = escolher_papeis(grupos)
        escuro = variante_escura(extraidas)
        claro = variante_clara(extraidas, fundo_claro)
        nome = nome_da_matiz(escuro.cores["primaria"].h)
    return Paleta(nome=nome, arquivo=caminho.name, miniatura=miniatura, grupos=grupos, extraidas=extraidas,
                  escuro=escuro, claro=claro, accent=destaque_gnome(escuro.cores["primaria"]), avisos=avisos,
                  arquivo_claro=caminho_claro.name if caminho_claro else "",
                  miniatura_claro=miniatura_claro, grupos_claro=grupos_claro, neutra=neutra)


def juntar_pares(arquivos: list[Path]) -> list[tuple[Path, Path | None]]:
    """NOME_escuro + NOME_claro viram uma entrada (escuro, claro); os outros ficam sozinhos."""
    por_nome = {f.stem: f for f in arquivos}
    entradas: list[tuple[Path, Path | None]] = []
    for f in arquivos:
        base, _, modo = f.stem.rpartition("_")
        if modo == "claro" and f"{base}_escuro" in por_nome:
            continue  # entra junto com o escuro
        par = por_nome.get(f"{base}_claro") if modo == "escuro" else None
        entradas.append((f, par))
    return entradas


def dar_nomes(paletas: list[Paleta]) -> None:
    """Nome pela cor dominante; se dois wallpapers dão o mesmo nome, entra a secundária."""
    for p in paletas:
        if sum(q.nome == p.nome for q in paletas) > 1:
            p.nome = f"{p.nome}-{nome_da_matiz(p.extraidas['secundaria'].h)}"


# --- Contraste ---

ANSI_NOMES = ["preto", "vermelho", "verde", "amarelo", "azul", "magenta", "ciano", "branco",
              "preto brilhante", "vermelho brilhante", "verde brilhante", "amarelo brilhante",
              "azul brilhante", "magenta brilhante", "ciano brilhante", "branco brilhante"]


def tabela_contraste(v: Variante) -> list[tuple[str, str, str, str, float, float]]:
    """(papel, uso, cor, sobre, contraste, mínimo) de cada cor que aparece como texto."""
    bg, sel = v.hex("fundo"), v.hex("superficie")
    linhas = [
        ("texto", "texto do terminal", v.texto.hex(), bg, TEXTO),
        ("superfície", "texto selecionado", v.texto.hex(), sel, TEXTO),
        ("primária", "$ do prompt (negrito) e cursor", v.hex("primaria"), bg, NEGRITO),
        ("secundária", "usuário@máquina (negrito)", v.hex("secundaria"), bg, NEGRITO),
        ("pasta", "pasta atual (negrito)", v.pasta.hex(), bg, NEGRITO),
        ("acento", "branch do git", v.hex("acento"), bg, TEXTO),
    ]
    linhas += [(f"ANSI {i}", ANSI_NOMES[i], v.ansi[i], bg, TEXTO) for i in range(16) if i not in v.isentas]
    return [(papel, uso, cor, sobre, contraste(cor, sobre), minimo) for papel, uso, cor, sobre, minimo in linhas]


# --- Saídas ---

def bloco_bash(paletas: list[Paleta]) -> str:
    q = shlex.quote
    linhas = [INICIO,
              f"readonly PALETAS=({' '.join(p.nome for p in paletas)})",
              "paleta_dados() {  # paleta_dados NOME escuro|claro: define P_* com as cores já calculadas",
              "  case $1:$2 in"]
    for p in paletas:
        for v in p.variantes():
            a = [f"'{x}'" for x in v.ansi]
            linhas += [
                f"    {p.nome}:{v.modo})",
                f"      P_WALLPAPER_ESCURO={q(p.wallpaper('escuro'))} P_WALLPAPER_CLARO={q(p.wallpaper('claro'))}",
                f"      P_ACCENT={p.accent} P_VIDRO='{p.vidro(v)}'",
                f"      P_FUNDO='{v.hex('fundo')}' P_SUPERFICIE='{v.hex('superficie')}' "
                f"P_PRIMARIA='{v.hex('primaria')}' P_SECUNDARIA='{v.hex('secundaria')}'",
                f"      P_ACENTO='{v.hex('acento')}' P_TEXTO='{v.texto.hex()}' P_PASTA='{v.pasta.hex()}'",
                f"      P_ANSI=({' '.join(a[:8])}",
                f"              {' '.join(a[8:])}) ;;",
            ]
    linhas += ["    *) return 1 ;;", "  esac", "}", FIM]
    return "\n".join(linhas) + "\n"


def atualizar_script(bloco: str) -> None:
    texto = SCRIPT.read_text(encoding="utf-8")
    ini, fim = texto.find(INICIO), texto.find(FIM)
    if ini < 0 or fim < ini:
        sys.exit(f"Marcadores das paletas não encontrados em {SCRIPT.name}")
    novo = texto[:ini] + bloco + texto[fim + len(FIM) + 1:]
    if novo == texto:
        print(f"{SCRIPT.name}: paletas já atualizadas")
    else:
        SCRIPT.write_text(novo, encoding="utf-8")
        print(f"{SCRIPT.name}: paletas gravadas")


def amostra(x: str, largura: int = 2) -> str:
    r, g, b = (int(x[i:i + 2], 16) for i in (1, 3, 5))
    return f"\033[48;2;{r};{g};{b}m{' ' * largura}\033[0m"


def origem(p: Paleta, v: Variante, papel: str) -> tuple[str, bool]:
    """De onde veio a cor de um papel, para o relatório e a prévia, e se ela foi ajustada para o
    contraste. Texto vazio: a cor saiu da imagem como está."""
    antes = p.extraidas[papel]
    if v.modo == "claro" and papel == "fundo" and p.arquivo_claro:
        return "do wallpaper claro", False
    if p.neutra and papel != "fundo":
        return "cinza, pela luminosidade", False
    if v.modo == "claro" and papel in ("fundo", "superficie"):
        return f"versão clara de {antes.hex()}", False
    if antes.hex() != v.hex(papel):
        verbo = "escurecida" if v.cores[papel].L < antes.L else "clareada"
        return f"{verbo} de {antes.hex()}", True
    return "", False


def relatorio(paletas: list[Paleta], cor: bool) -> str:
    sw = amostra if cor else (lambda x, largura=2: "")
    saida = []
    for p in paletas:
        arquivos = f"{p.arquivo} e {p.arquivo_claro}" if p.arquivo_claro else p.arquivo
        saida.append(f"\n{p.nome}  ({arquivos})  destaque do GNOME: {p.accent}")
        for v in p.variantes():
            saida.append(f"  [{v.modo}]  vidro {p.vidro(v)}")
            for papel in PAPEIS:
                nota, _ = origem(p, v, papel)
                saida.append(f"  {sw(v.hex(papel))} {ROTULOS[papel]:<11} {v.hex(papel)}{f'  ({nota})' if nota else ''}")
            saida.append(f"  {sw(v.pasta.hex())} {'pasta':<11} {v.pasta.hex()}")
            saida.append(f"  {sw(v.texto.hex())} {'texto':<11} {v.texto.hex()}")
            saida.append("  ANSI " + "".join(sw(x) for x in v.ansi[:8]) + "  " + " ".join(v.ansi[:8]))
            saida.append("       " + "".join(sw(x) for x in v.ansi[8:]) + "  " + " ".join(v.ansi[8:]))
            saida.append("  contraste:")
            for papel, uso, c, _sobre, r, minimo in tabela_contraste(v):
                marca = "ok" if r >= minimo else "FALHA"
                saida.append(f"    {papel:<11} {uso:<31} {c}  {r:5.2f}:1  (mín. {minimo:.1f})  {marca}")
        for aviso in p.avisos + p.escuro.avisos + p.claro.avisos:
            saida.append(f"  ! {aviso}")
    return "\n".join(saida)


def detalhes(paletas: list[Paleta]) -> str:
    saida = []
    for p in paletas:
        for arquivo, grupos in ((p.arquivo, p.grupos), (p.arquivo_claro, p.grupos_claro)):
            if not arquivo:
                continue
            saida.append(f"\n{arquivo}: grupos do k-means em OKLab")
            for g in sorted(grupos, key=lambda g: -g.fatia):
                c = g.cor
                saida.append(f"  {g.fatia * 100:5.1f}%  {c.hex()}  L={c.L:.3f} C={c.C:.3f} h={c.h:5.1f}")
    return "\n".join(saida)


# --- Prévia em HTML ---

CSS = """
:root {
  /* Faixa comparativa no topo; depois um bloco por paleta: tela com o vidro à esquerda,
     terminal à direita, papéis, cores ANSI e contraste embaixo */
  --chao: #0e0d12;
  --placa: #17161d;
  --borda: #2b2934;
  --tinta: #ecebf3;
  --tinta-2: #a3a0b3;
  --ok: #6fd3a6;
  --ajuste: #e9c46a;
  --ui: "Inter", system-ui, sans-serif;
  --mono: "Hack", "JetBrains Mono", ui-monospace, monospace;
  color-scheme: dark;
}
body { background: var(--chao); color: var(--tinta); font: 15px/1.55 var(--ui); }
.pagina { max-width: 1180px; margin: 0 auto; display: grid; gap: 64px;
  padding-block: 40px 72px;
  padding-left: max(16px, env(safe-area-inset-left, 0px));
  padding-right: max(16px, env(safe-area-inset-right, 0px)); }
h1, h2, h3 { margin: 0; text-wrap: balance; }
h1 { font-size: 2.1rem; font-weight: 650; letter-spacing: -0.025em; }
h2 { font-size: 1.7rem; font-weight: 650; letter-spacing: -0.02em; }
h3 { font-size: .74rem; font-weight: 600; letter-spacing: .09em; text-transform: uppercase; color: var(--tinta-2); }
p { margin: 0; }
code { font-family: var(--mono); font-size: .86em; }
a { color: inherit; }
a:focus-visible { outline: 2px solid var(--tinta); outline-offset: 3px; border-radius: 6px; }
.topo { display: grid; gap: 12px; }
.lead { max-width: 70ch; color: var(--tinta-2); }
.resumo { list-style: none; margin: 8px 0 0; padding: 0; display: grid; gap: 4px; }
.resumo a { display: grid; grid-template-columns: 7.5rem minmax(0, 1fr) 11rem; align-items: center;
  gap: 16px; padding: 10px 12px; border-radius: 10px; text-decoration: none; }
.resumo a:hover { background: var(--placa); }
.resumo b { font-size: 1.1rem; font-weight: 600; }
.resumo .info { color: var(--tinta-2); font-size: .85rem; text-align: right; }
.faixa { display: flex; height: 30px; border-radius: 7px; overflow: hidden; }
.faixa span { flex: 1; }
.faixa span:first-child { flex: 2.2; }
.paleta { display: grid; gap: 28px; scroll-margin-top: 16px; }
.cabeca { display: flex; flex-wrap: wrap; align-items: baseline; gap: 4px 18px; }
.meta { color: var(--tinta-2); font-size: .9rem; }
.chip { display: inline-flex; align-items: center; gap: 6px; }
.chip::before { content: ""; width: .8em; height: .8em; border-radius: 50%; background: var(--c); }
.dupla { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.12fr); gap: 20px; align-items: start; }
.tela { position: relative; margin: 0; border-radius: 12px; overflow: hidden; aspect-ratio: 16 / 9; max-width: 100%; }
.tela img { display: block; width: 100%; height: 100%; object-fit: cover; }
.painel { position: absolute; inset: 0 0 auto; height: 5.5%; backdrop-filter: blur(8px) saturate(1.15);
  -webkit-backdrop-filter: blur(8px) saturate(1.15); display: flex; justify-content: center; align-items: center;
  font-size: 10px; font-weight: 600; color: #fff; }
.dock { position: absolute; left: 50%; bottom: 3.5%; transform: translateX(-50%); display: flex; gap: 6px;
  padding: 6px 8px; border-radius: 14px; backdrop-filter: blur(8px) saturate(1.15);
  -webkit-backdrop-filter: blur(8px) saturate(1.15); box-shadow: inset 0 0 0 1px rgb(255 255 255 / .22); }
.dock i { width: 20px; height: 20px; border-radius: 6px; background: rgb(255 255 255 / .78); }
.dock i.ativo { box-shadow: 0 5px 0 -3px var(--c); }
.menu { position: absolute; top: 8%; right: 3%; width: 36%; padding: 8px; border-radius: 12px; display: grid; gap: 5px;
  backdrop-filter: blur(14px); -webkit-backdrop-filter: blur(14px); color: #fff; font-size: 10px; line-height: 1.2; }
.menu span { padding: 5px 8px; border-radius: 999px; background: rgb(255 255 255 / .12); }
.menu span.ligado { background: var(--c); }
.terminal { border-radius: 12px; overflow: hidden; box-shadow: 0 0 0 1px var(--borda); }
.terminal .barra { padding: 7px 12px; font: 600 12px var(--ui); text-align: center; background: rgb(255 255 255 / .05); }
.terminal pre { margin: 0; padding: 14px 16px 18px; font: 13px/1.62 var(--mono); overflow-x: auto; }
.bloco-info { display: grid; gap: 12px; }
.papeis { list-style: none; margin: 0; padding: 0; display: grid; gap: 14px 18px;
  grid-template-columns: repeat(auto-fill, minmax(200px, 1fr)); }
.papeis li { display: grid; grid-template-columns: 46px minmax(0, 1fr); gap: 0 12px; align-items: start; }
.papeis .amostra { grid-row: span 4; width: 46px; height: 46px; border-radius: 9px;
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / .14); }
.papeis b { font-weight: 600; }
.papeis small, .papeis .uso { color: var(--tinta-2); font-size: .8rem; }
.papeis small.aj { color: var(--ajuste); }
.ansi { list-style: none; margin: 0; padding: 0; display: grid; gap: 8px; grid-template-columns: repeat(8, minmax(0, 1fr)); }
.ansi li { display: grid; gap: 3px; font-size: .74rem; color: var(--tinta-2); font-variant-numeric: tabular-nums; }
.ansi .bloco { height: 36px; border-radius: 7px; display: flex; align-items: flex-end; padding: 3px 7px;
  font: 600 11px var(--mono); box-shadow: inset 0 0 0 1px rgb(255 255 255 / .1); }
.ansi code { color: var(--tinta); font-size: .72rem; }
.tabela { overflow-x: auto; }
table { border-collapse: collapse; width: 100%; font-size: .88rem; font-variant-numeric: tabular-nums; }
th, td { text-align: left; padding: 7px 10px; border-bottom: 1px solid var(--borda); white-space: nowrap; }
th { color: var(--tinta-2); font-weight: 500; font-size: .72rem; text-transform: uppercase; letter-spacing: .07em; }
td.num { text-align: right; }
.aa { display: inline-block; padding: 1px 8px; border-radius: 5px; font-weight: 700; font-family: var(--mono); }
.ok { color: var(--ok); }
.aj { color: var(--ajuste); }
.avisos { margin: 0; padding-left: 1.1em; color: var(--ajuste); font-size: .88rem; }
@media (max-width: 860px) {
  .dupla { grid-template-columns: minmax(0, 1fr); }
  .resumo a { grid-template-columns: 6rem minmax(0, 1fr); }
  .resumo .info { grid-column: 1 / -1; text-align: left; }
  .ansi { grid-template-columns: repeat(4, minmax(0, 1fr)); }
}
"""

USOS = {"fundo": "fundo do terminal, véu dos menus e do vidro fosco", "superficie": "seleção no terminal",
        "primaria": "$ e cursor; a do modo escuro escolhe o destaque e, nas paletas com cor, tinge o vidro",
        "secundaria": "usuário@máquina",
        "acento": "branch do git"}


def _rgba(x: str, alfa: float) -> str:
    r, g, b = (int(x[i:i + 2], 16) for i in (1, 3, 5))
    return f"rgb({r} {g} {b} / {alfa})"


def _num(r: float) -> str:
    return f"{r:.2f}".replace(".", ",")


def _sp(texto: str, cor: str = "", negrito: bool = False, fundo: str = "") -> str:
    estilo = ";".join(s for s in (cor and f"color:{cor}", fundo and f"background:{fundo}",
                                  negrito and "font-weight:700") if s)
    return f'<span style="{estilo}">{html.escape(texto)}</span>'


def _terminal(p: Paleta, v: Variante) -> str:
    a = v.ansi
    prompt = (_sp("dev", v.hex("secundaria"), True) + _sp("@ubuntu", v.hex("secundaria"), True) + ":"
              + _sp("~/beautiful-Ubuntu", v.pasta.hex(), True) + " "
              + _sp("(main)", v.hex("acento")) + _sp("$", v.hex("primaria"), True) + " ")
    pasta = lambda n: _sp(n, a[4], True)  # noqa: E731
    linhas = [
        prompt + "ls",
        "  ".join([pasta("docs"), _sp("README.md", v.texto.hex(), fundo=v.hex("superficie")),
                   _sp("setup-ubuntu.sh", a[2], True), pasta("tools"), pasta("wlppr")]),
        prompt + "git status -s",
        " " + _sp("M", a[1]) + " setup-ubuntu.sh",
        _sp("A", a[2]) + "  tools/extrair-paletas.py",
        _sp("??", a[1]) + " wlppr/",
        prompt + "grep -rn picture-uri docs/",
        _sp("docs/roadmap.md", a[5]) + _sp(":", a[6]) + _sp("9", a[2]) + _sp(":", a[6])
        + "… background " + _sp("picture-uri", a[1], True) + " / " + _sp("picture-uri", a[1], True) + "-dark …",
        prompt + f"./setup-ubuntu.sh --paleta {p.nome} --{v.modo}"
        + f'<span style="background:{v.hex("primaria")}"> </span>',
    ]
    barra = "rgb(255 255 255 / .05)" if v.modo == "escuro" else "rgb(0 0 0 / .05)"
    return (f'<div class="terminal" style="background:{v.hex("fundo")};color:{v.texto.hex()}">'
            f'<div class="barra" style="color:{_rgba(v.texto.hex(), 0.75)};background:{barra}">'
            f'dev@ubuntu: ~/beautiful-Ubuntu</div><pre>{chr(10).join(linhas)}</pre></div>')


def _jpeg(miniatura: Image.Image) -> str:
    buf = io.BytesIO()
    miniatura.save(buf, "JPEG", quality=80, optimize=True)
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()


def _tela(p: Paleta, v: Variante, imagem: str) -> str:
    """A área de trabalho no modo da variante: vidro da barra e da dock, menu com o véu do fundo."""
    vidro = f"background:{_rgba(p.vidro(v), 0.25)}"
    menu = f"background:{_rgba(v.hex('fundo'), 0.62)};color:{v.texto.hex()}"
    accent = DESTAQUES[p.accent]
    return (f'<figure class="tela" style="--c:{accent}"><img src="{imagem}" '
            f'alt="Wallpaper {html.escape(p.wallpaper(v.modo))}">'
            f'<div class="painel" style="{vidro}">sáb 28 de nov 16:40</div>'
            f'<div class="menu" style="{menu}"><span class="ligado">Wi-Fi</span><span>Bluetooth</span>'
            f'<span class="ligado">Luz noturna</span></div>'
            f'<div class="dock" style="{vidro}"><i></i><i class="ativo"></i><i></i><i></i><i></i></div></figure>')


def _papeis(p: Paleta, v: Variante) -> str:
    itens = []
    for papel in PAPEIS:
        texto, ajustada = origem(p, v, papel)
        nota = f'<small{" class=aj" if ajustada else ""}>{html.escape(texto or "como saiu da imagem")}</small>'
        itens.append(f'<li><span class="amostra" style="background:{v.hex(papel)}"></span><b>{ROTULOS[papel]}</b>'
                     f'<code>{v.hex(papel)}</code><span class="uso">{USOS[papel]}</span>{nota}</li>')
    if p.neutra:
        derivada = matiz = "cinza, pela luminosidade"
    else:
        derivada = "primária mais clara" if v.modo == "escuro" else "primária mais escura"
        matiz = "matiz do fundo"
    for rotulo, cor, uso, nota in (("pasta", v.pasta, "pasta atual no prompt", derivada),
                                   ("texto", v.texto, "texto do terminal", matiz)):
        itens.append(f'<li><span class="amostra" style="background:{cor.hex()}"></span><b>{rotulo}</b>'
                     f'<code>{cor.hex()}</code><span class="uso">{uso}</span><small>{nota}</small></li>')
    return f'<ul class="papeis">{"".join(itens)}</ul>'


def _ansi(v: Variante) -> str:
    bg, itens = v.hex("fundo"), []
    for i, x in enumerate(v.ansi):
        rotulo_cor = "#ffffff" if luminancia(x) < 0.18 else "#000000"
        nota = "fundo" if i in v.isentas else f"{_num(contraste(x, bg))}:1"
        itens.append(f'<li><span class="bloco" style="background:{x};color:{rotulo_cor}">{i}</span>'
                     f'<code>{x}</code><span>{nota}</span></li>')
    return f'<ul class="ansi">{"".join(itens)}</ul>'


def _contraste(v: Variante) -> str:
    linhas = []
    for papel, uso, cor, sobre, r, minimo in tabela_contraste(v)[:6]:
        situacao = '<span class="ok">ok</span>' if r >= minimo else '<span class="aj">abaixo</span>'
        linhas.append(f'<tr><td>{papel}</td><td>{uso}</td>'
                      f'<td><span class="aa" style="color:{cor};background:{sobre}">Aa</span> <code>{cor}</code></td>'
                      f'<td><code>{sobre}</code></td><td class="num">{_num(r)}:1</td>'
                      f'<td class="num">{_num(minimo)}:1</td><td>{situacao}</td></tr>')
    return ('<div class="tabela"><table><thead><tr><th>Papel</th><th>Uso</th><th>Cor</th><th>Sobre</th>'
            '<th>Contraste</th><th>Mínimo</th><th></th></tr></thead><tbody>'
            + "".join(linhas) + "</tbody></table></div>")


def gerar_previa(paletas: list[Paleta]) -> str:
    resumo, secoes = [], []
    for p in paletas:
        faixa = "".join(f'<span style="background:{p.escuro.hex(x)}"></span>' for x in PAPEIS)
        resumo.append(f'<li><a href="#{p.nome}"><b>{p.nome}</b><span class="faixa">{faixa}</span>'
                      f'<span class="info">destaque {p.accent}</span></a></li>')
        avisos = "".join(f"<li>{html.escape(a)}</li>" for a in p.avisos + p.escuro.avisos + p.claro.avisos)
        e, c = p.escuro, p.claro
        arquivos = " e ".join(f"<code>{html.escape(a)}</code>" for a in (p.arquivo, p.arquivo_claro) if a)
        contraste_claro = f'<div class="bloco-info"><h3>Contraste no modo claro</h3>{_contraste(c)}</div>'
        if p.miniatura_claro:  # par: a tela clara com o wallpaper dela, e o contraste embaixo
            claro = f'<div class="dupla">{_tela(p, c, _jpeg(p.miniatura_claro))}{_terminal(p, c)}</div>{contraste_claro}'
        else:
            claro = f'<div class="dupla">{_terminal(p, c)}{contraste_claro}</div>'
        secoes.append(
            f'<section class="paleta" id="{p.nome}">'
            f'<div class="cabeca"><h2>{p.nome}</h2><p class="meta">{arquivos} · '
            f'destaque do GNOME <span class="chip" style="--c:{DESTAQUES[p.accent]}">{p.accent}</span></p></div>'
            f'<div class="dupla">{_tela(p, e, _jpeg(p.miniatura))}{_terminal(p, e)}</div>'
            f'<div class="bloco-info"><h3>Papéis no modo escuro</h3>{_papeis(p, e)}</div>'
            f'<div class="bloco-info"><h3>Cores ANSI no modo escuro e contraste sobre o fundo</h3>{_ansi(e)}</div>'
            f'<div class="bloco-info"><h3>Contraste no modo escuro</h3>{_contraste(e)}</div>'
            + claro +
            f'<div class="bloco-info"><h3>Papéis no modo claro</h3>{_papeis(p, c)}</div>'
            f'<div class="bloco-info"><h3>Cores ANSI no modo claro e contraste sobre o fundo</h3>{_ansi(c)}</div>'
            + (f'<ul class="avisos">{avisos}</ul>' if avisos else "") + "</section>")
    return (
        '<!doctype html>\n<meta charset="utf-8">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">\n'
        '<title>Paletas do setup-ubuntu</title>\n'
        '<meta name="claude:viewport-fit-sides" content="cover">\n'
        '<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700'
        '&family=JetBrains+Mono:wght@400;700&display=swap">\n'
        f"<style>{CSS}</style>\n"
        '<main class="pagina"><header class="topo"><h1>Paletas do setup-ubuntu</h1>'
        '<p class="lead">Uma paleta por wallpaper de <code>wlppr/</code> (ou por par '
        '<code>NOME_escuro</code>/<code>NOME_claro</code>, um para cada modo), tirada por k-means em OKLab; '
        'uma imagem sem cor vira a paleta neutra, em cinzas. '
        'Com <code>./setup-ubuntu.sh --paleta NOME</code> ela vira o tema do terminal, o prompt do Starship, '
        'o tom do vidro, a cor de destaque do GNOME e o papel de parede; <code>--escuro</code> e '
        '<code>--claro</code> escolhem a variante. Contraste mínimo sobre o fundo: '
        '4,5:1 para texto normal e 3:1 para o prompt em negrito.</p>'
        f'<ul class="resumo">{"".join(resumo)}</ul></header>'
        + "".join(secoes) + "</main>\n")


def main() -> None:
    ap = argparse.ArgumentParser(description="Extrai as paletas dos wallpapers para o setup-ubuntu.sh.")
    ap.add_argument("pasta", nargs="?", type=Path, default=RAIZ / "wlppr", help="pasta dos wallpapers (padrão: wlppr/)")
    ap.add_argument("--previa", type=Path, metavar="ARQUIVO.html", help="gera uma prévia em HTML")
    ap.add_argument("--atualizar", action="store_true", help="grava as paletas no setup-ubuntu.sh")
    ap.add_argument("--bash", action="store_true", help="imprime só o bloco que vai para o script")
    ap.add_argument("--detalhes", action="store_true", help="mostra também os grupos do k-means")
    args = ap.parse_args()

    arquivos = sorted(f for f in args.pasta.iterdir() if f.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp"))
    if not arquivos:
        sys.exit(f"Nenhuma imagem em {args.pasta}")
    paletas = [extrair(escuro, claro) for escuro, claro in juntar_pares(arquivos)]
    dar_nomes(paletas)
    bloco = bloco_bash(paletas)

    if args.bash:
        print(bloco, end="")
        return
    print(relatorio(paletas, sys.stdout.isatty()))
    if args.detalhes:
        print(detalhes(paletas))
    if args.previa:
        args.previa.write_text(gerar_previa(paletas), encoding="utf-8")
        print(f"\nPrévia: {args.previa}")
    if args.atualizar:
        atualizar_script(bloco)


if __name__ == "__main__":
    main()
