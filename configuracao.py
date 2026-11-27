"""Configuracao escolhida pela validacao cruzada (ver resultados/experimentos_cv.csv)."""

# Recorte do rosto pelo detector, margem -5% (corta parte do cabelo e do fundo);
# HOG igual ao do Projeto III e LBP uniforme (P = 8, R = 2) em grade 7 x 7.
CONFIG_FINAL = {
    "recorte": "rosto",
    "margem": -0.05,
    "fracao": 0.65,
    "hog": {"tamanho": 128, "celula": 16, "orientacoes": 9},
    "lbp": {"tamanho": 128, "pontos": 8, "raio": 2, "grade": 7, "metodo": "nri_uniform"},
}

# Padronizacao, PCA com 95% da variancia, branqueamento, norma L2 por foto e
# copias espelhadas das fotos de treino.
OPCOES_FINAL = {"pca": 0.95, "branquear": True, "norma_l2": True, "aug": True}
