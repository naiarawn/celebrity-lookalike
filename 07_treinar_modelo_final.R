#### MODELO FINAL PARA FOTOS NOVAS ####
# Reajusta o SVM com melhor acuracia na validacao cruzada (06_modelos.R)
# usando todas as 778 fotos e seus espelhos, e salva modelo/modelo_final.rds.
#
# Como este modelo ja viu as 240 fotos de teste, ele serve para prever fotos
# novas, nao para medir desempenho (as metricas vem de 06_modelos.R).
#
# Execute na pasta melhoria_acuracia, depois de 06_modelos.R:
#   Rscript scripts/07_treinar_modelo_final.R

library(tidymodels)

dir.create("modelo", showWarnings = FALSE)


#### 1. ESCOLHER O MODELO PELA VALIDACAO CRUZADA ####

comparacao <- readr::read_csv("resultados/r_comparacao.csv", show_col_types = FALSE)
melhores <- readr::read_csv("resultados/r_melhores.csv",
                            col_types = readr::cols(.default = "c"))

# Entre os SVMs (os melhores modelos e os unicos com votos por classe),
# escolher o de maior acuracia media nos 5 folds. O teste nao entra na escolha.
escolhido <- comparacao |>
  filter(grepl("^SVM", modelo)) |>
  slice_max(acuracia_cv, n = 1, with_ties = FALSE)

parametros <- melhores |> filter(modelo == escolhido$modelo)
print(escolhido)
print(parametros)

especificacao <- switch(
  escolhido$modelo,
  "SVM radial" = svm_rbf(cost = as.numeric(parametros$cost),
                         rbf_sigma = as.numeric(parametros$rbf_sigma)),
  "SVM polinomial" = svm_poly(cost = as.numeric(parametros$cost),
                              degree = as.integer(parametros$degree),
                              scale_factor = 1)
) |>
  set_engine("kernlab", scaled = FALSE, prob.model = FALSE) |>
  set_mode("classification")


#### 2. DADOS: TODAS AS FOTOS E SEUS ESPELHOS ####

atributos <- readr::read_csv("dados/atributos.csv.gz", show_col_types = FALSE)
colunas <- grep("^atr_", names(atributos), value = TRUE)

dados <- atributos |>
  mutate(celebridade = factor(celebridade, levels = sort(unique(celebridade)))) |>
  select(celebridade, all_of(colunas))

c(linhas = nrow(dados), classes = nlevels(dados$celebridade))


#### 3. MESMA RECEITA DO 06_modelos.R ####

receita <- recipe(celebridade ~ ., data = dados) |>
  step_zv(all_predictors()) |>
  step_normalize(all_predictors()) |>
  step_pca(all_predictors(), threshold = 0.95) |>
  step_normalize(all_predictors()) |>
  step_spatialsign(all_predictors())


#### 4. AJUSTAR E SALVAR ####

modelo <- workflow() |>
  add_recipe(receita) |>
  add_model(especificacao) |>
  fit(data = dados)

# Salvar sem as copias repetidas dos vetores de suporte (~570 MB -> ~70 MB);
# modelo/prever_foto.R as remonta ao prever. O modelo e o mesmo.
source("scripts/compactar_modelo.R")
saveRDS(compactar_modelo(modelo), "modelo/modelo_final.rds")
cat("Arquivo salvo:", round(file.size("modelo/modelo_final.rds") / 2^20, 1), "MB\n")

n_componentes <- ncol(bake(extract_recipe(modelo), new_data = dados[1, ])) - 1
info <- c(
  paste("Modelo:", escolhido$modelo),
  paste("Hiperparametros:", {
    h <- unlist(parametros[intersect(c("cost", "degree", "rbf_sigma"), names(parametros))])
    h <- h[!is.na(h)]
    paste(names(h), h, sep = " = ", collapse = "; ")
  }),
  paste("Acuracia na validacao cruzada (538 fotos):", round(escolhido$acuracia_cv, 4)),
  paste("Acuracia no teste (240 fotos, modelo ajustado so no treino):",
        round(escolhido$acuracia_teste, 4)),
  paste("Fotos usadas neste ajuste: 778 originais + 778 espelhadas"),
  paste("Componentes da PCA:", n_componentes),
  paste("Atributos por foto:", length(colunas), "(HOG + LBP do rosto recortado)")
)
writeLines(info, "modelo/modelo_final_info.txt")
writeLines(info)
