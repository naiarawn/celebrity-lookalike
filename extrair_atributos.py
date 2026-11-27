"""Extrai os atributos do modelo final (HOG + LBP do rosto) de fotos novas.

Aplica o mesmo recorte e os mesmos descritores usados no treino
(extratores.py e configuracao.py): primeiro procura esses arquivos na mesma
pasta deste script (como no app Shiny) e, se nao estiverem ali, em ../scripts.
Usado por modelo/prever_foto.R e por app_shiny/app.R.

Uso:
    python extrair_atributos.py saida.csv foto1.jpg [foto2.png ...]
    python extrair_atributos.py saida.csv foto.jpg --recortes pasta
"""

import argparse
import csv
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

# A pasta deste script ja vem primeiro no sys.path; ../scripts fica como alternativa
sys.path.append(str(Path(__file__).resolve().parents[1] / "scripts"))

from configuracao import CONFIG_FINAL  # noqa: E402
from extratores import detectar_rosto, extrair, recortar  # noqa: E402

LADO_DETECCAO = 640  # fotos grandes sao reduzidas so para localizar o rosto


def carregar(caminho):
    with Image.open(caminho) as imagem:
        # Respeita a orientacao gravada pelo celular (EXIF)
        imagem = ImageOps.exif_transpose(imagem)
        return np.asarray(imagem.convert("RGB"))


def localizar_rosto(rgb):
    """Caixa do maior rosto na escala da foto original, ou None."""
    altura, largura = rgb.shape[:2]
    escala = min(1.0, LADO_DETECCAO / max(altura, largura))
    reduzida = rgb
    if escala < 1.0:
        tamanho = (round(largura * escala), round(altura * escala))
        reduzida = np.asarray(Image.fromarray(rgb).resize(tamanho, Image.LANCZOS))
    # Primeiro com o mesmo limite usado nas fotos da base (mesma caixa do treino);
    # se nada aparecer, aceita rostos menores (fotos de corpo inteiro, por exemplo)
    caixa = detectar_rosto(reduzida, fracao_minima=0.25)
    if caixa is None:
        caixa = detectar_rosto(reduzida, fracao_minima=0.08)
    if caixa is None:
        return None
    return tuple(valor / escala for valor in caixa)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("saida")
    parser.add_argument("fotos", nargs="+")
    parser.add_argument("--recortes", help="pasta para salvar o recorte visto pelo modelo")
    args = parser.parse_args()

    if args.recortes:
        Path(args.recortes).mkdir(parents=True, exist_ok=True)

    linhas = []
    for foto in args.fotos:
        rgb = carregar(foto)
        caixa = localizar_rosto(rgb)
        atributos = extrair(rgb, CONFIG_FINAL, caixa)
        linhas.append([Path(foto).name, int(caixa is not None), *atributos])
        if args.recortes:
            recorte = recortar(rgb, CONFIG_FINAL["recorte"], caixa,
                               CONFIG_FINAL["fracao"], CONFIG_FINAL["margem"])
            Image.fromarray(np.ascontiguousarray(recorte)).resize((128, 128)).save(
                Path(args.recortes) / f"{Path(foto).stem}_recorte.png")
        situacao = "rosto detectado" if caixa is not None else "rosto NAO detectado (recorte central)"
        print(f"{Path(foto).name}: {situacao}")

    with open(args.saida, "w", encoding="utf-8", newline="") as arquivo:
        tabela = csv.writer(arquivo)
        n = len(linhas[0]) - 2
        tabela.writerow(["arquivo", "rosto_detectado", *[f"atr_{i}" for i in range(1, n + 1)]])
        tabela.writerows(linhas)


if __name__ == "__main__":
    main()
