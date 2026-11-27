# Compacta o workflow com SVM (kernlab) para salvar em .rds.
#
# O kernlab guarda uma copia dos vetores de suporte para cada uma das 780
# comparacoes um-contra-um (cerca de 500 MB neste modelo). Todas essas copias
# sao linhas da matriz de treino ja transformada pela receita, que o workflow
# guarda em pre$mold$predictors. A compactacao remove as copias e mantem os
# indices (alphaindex); restaurar_svm() em modelo/prever_foto.R remonta as
# copias. O modelo restaurado e identico ao original.
#
# Tambem retira os dados brutos da receita nao treinada e as colunas da PCA
# que nao sao usadas (o modelo usa apenas os num_comp primeiros componentes).

compactar_modelo <- function(modelo) {
  svm <- modelo$fit$fit$fit
  X <- as.matrix(modelo$pre$mold$predictors)
  iguais <- vapply(seq_along(svm@xmatrix), function(p) {
    isTRUE(all.equal(unname(svm@xmatrix[[p]]),
                     unname(X[svm@alphaindex[[p]], , drop = FALSE]), tolerance = 0))
  }, logical(1))
  stopifnot(all(iguais))
  svm@xmatrix <- list()
  modelo$fit$fit$fit <- svm

  receita <- modelo$pre$actions$recipe$recipe
  receita$template <- receita$template[0, ]
  modelo$pre$actions$recipe$recipe <- receita

  passos <- modelo$pre$mold$blueprint$recipe$steps
  for (i in seq_along(passos)) {
    if (inherits(passos[[i]], "step_pca")) {
      k <- passos[[i]]$num_comp
      passos[[i]]$res$rotation <- passos[[i]]$res$rotation[, seq_len(k), drop = FALSE]
    }
  }
  modelo$pre$mold$blueprint$recipe$steps <- passos
  modelo
}
