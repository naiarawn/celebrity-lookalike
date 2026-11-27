"""Extratores de atributos das fotos: recorte do rosto, HOG e LBP.

Todas as funcoes recebem uma imagem RGB (array uint8) e devolvem um vetor
numerico. O mesmo modulo serve aos experimentos e a exportacao final.
"""

from functools import lru_cache

import numpy as np
from PIL import Image
from skimage import data as skdata
from skimage.color import rgb2gray
from skimage.exposure import equalize_adapthist
from skimage.feature import Cascade, hog, local_binary_pattern
from skimage.transform import resize


def carregar_rgb(caminho):
    with Image.open(caminho) as imagem:
        return np.asarray(imagem.convert("RGB"))


# ---------------------------------------------------------------------------
# Recorte

@lru_cache(maxsize=1)
def _detector():
    return Cascade(skdata.lbp_frontal_face_cascade_filename())


def detectar_rosto(rgb, fracao_minima=0.25):
    """Devolve (linha, coluna, altura, largura) do maior rosto ou None.

    fracao_minima e o menor lado aceito para o rosto, relativo ao menor lado
    da foto (0,25 nas fotos da base, que ja vem centradas no rosto).
    """
    cinza = rgb2gray(rgb)
    lado = min(cinza.shape)
    minimo = max(24, int(lado * fracao_minima))
    caixas = _detector().detect_multi_scale(
        img=cinza,
        scale_factor=1.1,
        step_ratio=1,
        min_size=(minimo, minimo),
        max_size=(lado, lado),
        min_neighbor_number=3,
    )
    if not caixas:
        return None
    maior = max(caixas, key=lambda c: c["width"] * c["height"])
    return maior["r"], maior["c"], maior["height"], maior["width"]


def recorte_central(rgb, fracao):
    altura, largura = rgb.shape[:2]
    lado = int(round(min(altura, largura) * fracao))
    topo = (altura - lado) // 2
    esquerda = (largura - lado) // 2
    return rgb[topo:topo + lado, esquerda:esquerda + lado]


def recorte_caixa(rgb, caixa, margem):
    """Recorta um quadrado em torno da caixa do rosto, com margem relativa."""
    linha, coluna, altura, largura = caixa
    centro_l = linha + altura / 2
    centro_c = coluna + largura / 2
    lado = max(altura, largura) * (1 + 2 * margem)
    topo = int(round(centro_l - lado / 2))
    esquerda = int(round(centro_c - lado / 2))
    lado = int(round(lado))
    # Completar com a borda quando o quadrado sai da foto
    pad = max(0, -topo, -esquerda,
              topo + lado - rgb.shape[0], esquerda + lado - rgb.shape[1])
    if pad:
        rgb = np.pad(rgb, ((pad, pad), (pad, pad), (0, 0)), mode="edge")
        topo += pad
        esquerda += pad
    return rgb[topo:topo + lado, esquerda:esquerda + lado]


def recortar(rgb, modo="inteira", caixa=None, fracao=0.7, margem=0.15):
    if modo == "inteira":
        return rgb
    if modo == "central":
        return recorte_central(rgb, fracao)
    if modo == "rosto":
        if caixa is None:
            return recorte_central(rgb, fracao)
        return recorte_caixa(rgb, caixa, margem)
    raise ValueError(modo)


# ---------------------------------------------------------------------------
# Atributos

def preparar_cinza(rgb, tamanho, clahe=False):
    # Mesma ordem do Projeto III: redimensionar o RGB e depois converter
    cinza = rgb2gray(resize(rgb, (tamanho, tamanho), anti_aliasing=True))
    if clahe:
        cinza = equalize_adapthist(cinza, clip_limit=0.01)
    return cinza


def atributos_hog(cinza, celula=16, orientacoes=9, bloco=2):
    return hog(
        cinza,
        orientations=orientacoes,
        pixels_per_cell=(celula, celula),
        cells_per_block=(bloco, bloco),
        block_norm="L2-Hys",
        feature_vector=True,
    )


def atributos_lbp(cinza, pontos=8, raio=1, grade=8, metodo="nri_uniform"):
    """Histogramas de LBP em uma grade grade x grade sobre o rosto."""
    imagem = np.round(cinza * 255).astype(np.uint8)
    codigos = local_binary_pattern(imagem, pontos, raio, method=metodo)
    n_bins = int(codigos.max()) + 1 if metodo == "default" else {
        "uniform": pontos + 2,
        "nri_uniform": pontos * (pontos - 1) + 3,
    }[metodo]
    altura, largura = codigos.shape
    limites_l = np.linspace(0, altura, grade + 1).astype(int)
    limites_c = np.linspace(0, largura, grade + 1).astype(int)
    histogramas = []
    for i in range(grade):
        for j in range(grade):
            regiao = codigos[limites_l[i]:limites_l[i + 1], limites_c[j]:limites_c[j + 1]]
            h = np.bincount(regiao.ravel().astype(int), minlength=n_bins).astype(float)
            histogramas.append(h / max(h.sum(), 1.0))
    # Raiz quadrada (distancia de Hellinger) suaviza contagens dominantes
    return np.sqrt(np.concatenate(histogramas))


def extrair(rgb, config, caixa=None, espelhar=False):
    """Aplica recorte, espelhamento e os descritores definidos em config."""
    recorte = recortar(
        rgb,
        modo=config.get("recorte", "inteira"),
        caixa=caixa,
        fracao=config.get("fracao", 0.7),
        margem=config.get("margem", 0.15),
    )
    if espelhar:
        recorte = recorte[:, ::-1]
    partes = []
    if "hog" in config:
        h = config["hog"]
        cinza = preparar_cinza(recorte, h.get("tamanho", 128), config.get("clahe", False))
        partes.append(atributos_hog(cinza, h.get("celula", 16), h.get("orientacoes", 9),
                                    h.get("bloco", 2)))
    if "lbp" in config:
        # Um dicionario ou uma lista deles (LBP em varios raios)
        lbps = config["lbp"] if isinstance(config["lbp"], list) else [config["lbp"]]
        for lb in lbps:
            cinza = preparar_cinza(recorte, lb.get("tamanho", 128), config.get("clahe", False))
            partes.append(atributos_lbp(cinza, lb.get("pontos", 8), lb.get("raio", 1),
                                        lb.get("grade", 8), lb.get("metodo", "nri_uniform")))
    return np.concatenate(partes)
