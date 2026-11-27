library(shiny)
library(workflows)

limite_foto <- 10 * 1024^2
options(shiny.maxRequestSize = 11 * 1024^2)

# O .rds foi salvo compacto (scripts/compactar_modelo.R): as copias dos
# vetores de suporte de cada comparacao um-contra-um sao remontadas uma vez,
# ao abrir o app, a partir da matriz de treino guardada no workflow.
restaurar_svm <- function(modelo) {
  svm <- modelo$fit$fit$fit
  if (length(svm@xmatrix) == 0L) {
    X <- as.matrix(modelo$pre$mold$predictors)
    svm@xmatrix <- lapply(svm@alphaindex, function(i) X[i, , drop = FALSE])
    modelo$fit$fit$fit <- svm
  }
  modelo
}

modelo <- restaurar_svm(readRDS("modelo_final.rds"))
receita <- extract_recipe(modelo)
svm_parsnip <- extract_fit_parsnip(modelo)
svm <- extract_fit_engine(modelo)
classes <- kernlab::lev(svm)

extrator <- normalizePath("extrair_atributos.py", winslash = "/", mustWork = TRUE)
python <- Sys.getenv("SHINY_PYTHON", unset = "python")

tipo_foto <- function(caminho) {
  bytes <- readBin(caminho, "raw", n = 8L)
  if (identical(bytes, as.raw(c(137, 80, 78, 71, 13, 10, 26, 10)))) {
    return("image/png")
  }
  if (identical(head(bytes, 3L), as.raw(c(255, 216, 255)))) {
    return("image/jpeg")
  }
  NULL
}

prever_foto <- function(caminho) {
  arquivo_atributos <- tempfile(fileext = ".csv")
  on.exit(unlink(arquivo_atributos))

  # O extrator recorta o rosto e produz os mesmos atributos (HOG + LBP) do treino.
  log_python <- suppressWarnings(system2(
    python, shQuote(c(extrator, arquivo_atributos, caminho)),
    stdout = TRUE, stderr = TRUE
  ))
  if (!is.null(attr(log_python, "status")) || !file.exists(arquivo_atributos)) {
    stop(paste(c("Falha na extração dos atributos.", log_python), collapse = "\n"))
  }

  # read.csv e bem mais rapido que readr para uma linha com 4.657 colunas
  atributos <- utils::read.csv(arquivo_atributos, check.names = FALSE)
  preditores <- tibble::as_tibble(atributos[startsWith(names(atributos), "atr_")])
  componentes <- recipes::bake(receita, new_data = preditores)

  classe <- as.character(predict(svm_parsnip, componentes)$.pred_class[[1L]])
  # Votos nas comparacoes um-contra-um: segunda e terceira mais parecidas
  votos <- kernlab::predict(svm, componentes, type = "votes")[, 1L]
  ordem <- classes[order(votos, decreasing = TRUE)]

  list(
    classe = classe,
    outras = setdiff(ordem, classe)[1:2],
    rosto = atributos$rosto_detectado[[1L]] == 1
  )
}

ui <- fluidPage(
  lang = "pt-BR",
  title = "Qual celebridade se parece com você?",
  tags$head(
    tags$link(rel = "stylesheet", href = "estilo.css"),
    tags$script(src = "camera.js", defer = "defer")
  ),
  tags$main(
    class = "pagina",
    tags$header(
      class = "cabecalho",
      tags$p(class = "disciplina", "PROJETO III · MODELAGEM DE BIG DATA"),
      tags$h1("Qual celebridade se parece com você?"),
      tags$p(class = "introducao", "Envie ou tire uma foto e descubra qual das 40 celebridades o modelo escolhe.")
    ),
    div(
      class = "painel",
      tags$section(
        class = "controles", `aria-labelledby` = "titulo-foto",
        tags$h2(id = "titulo-foto", "Sua foto"),
        tags$p("Use uma foto nítida, com uma pessoa e o rosto de frente."),
        fileInput(
          "foto", "Arquivo da foto", accept = c(".jpg", ".jpeg", ".png"),
          buttonLabel = "Escolher", placeholder = "Nenhum arquivo"
        ),
        tags$p(class = "formatos", "JPG ou PNG, até 10 MB."),
        div(
          class = "camera-acoes",
          tags$button(id = "camera-abrir", type = "button", class = "btn btn-default",
                      `aria-controls` = "camera-painel", "Abrir câmera"),
          tags$button(id = "camera-tirar", type = "button", class = "btn btn-default",
                      hidden = NA, disabled = NA, "Tirar foto"),
          tags$button(id = "camera-cancelar", type = "button", class = "btn btn-default",
                      hidden = NA, "Cancelar")
        ),
        tags$p(id = "camera-status", class = "formatos", role = "status"),
        actionButton("avaliar", "Avaliar foto", class = "botao-avaliar"),
        div(class = "resultado", `aria-live` = "polite", uiOutput("resultado"))
      ),
      tags$section(
        class = "visualizacao", `aria-labelledby` = "titulo-previa",
        tags$h2(id = "titulo-previa", "Prévia"),
        div(
          class = "moldura",
          div(id = "camera-painel", hidden = NA,
              tags$video(id = "camera-video", autoplay = NA, muted = NA,
                         playsinline = NA, `aria-label` = "Imagem ao vivo da câmera")),
          uiOutput("previa")
        )
      )
    ),
    tags$footer(
      "A previsão é uma classificação visual entre as 40 classes do projeto. ",
      "Modelo: SVM polinomial com HOG e LBP do rosto recortado (74,6% de acurácia no teste)."
    )
  )
)

server <- function(input, output, session) {
  arquivo <- reactive({
    foto <- input$foto
    if (is.null(foto)) return(NULL)
    if (foto$size > limite_foto) return(list(erro = "Escolha uma foto de até 10 MB."))
    tipo <- tipo_foto(foto$datapath)
    if (is.null(tipo)) return(list(erro = "Escolha um arquivo JPG ou PNG válido."))
    list(caminho = foto$datapath, tipo = tipo)
  })

  avaliacao <- reactiveVal(NULL)
  observeEvent(input$foto, avaliacao(NULL))

  observeEvent(input$avaliar, {
    foto <- arquivo()
    if (is.null(foto)) {
      avaliacao(list(erro = "Escolha uma foto para avaliar."))
      return()
    }
    if (!is.null(foto$erro)) return()

    resultado <- withProgress(message = "Avaliando a foto…", value = 0.5, {
      tryCatch(
        prever_foto(foto$caminho),
        error = function(erro) {
          message(conditionMessage(erro))
          list(erro = "Não foi possível avaliar a foto. Tente outro arquivo JPG ou PNG.")
        }
      )
    })
    avaliacao(resultado)
  })

  output$previa <- renderUI({
    foto <- arquivo()
    if (is.null(foto$caminho)) {
      return(div(class = "sem-foto", "Sua foto aparecerá aqui."))
    }
    tags$img(src = base64enc::dataURI(file = foto$caminho, mime = foto$tipo),
             alt = "Prévia da foto enviada")
  })

  output$resultado <- renderUI({
    dados <- avaliacao()
    erro <- arquivo()$erro
    if (is.null(erro)) erro <- dados$erro
    if (!is.null(erro)) return(tags$p(class = "erro", erro))
    if (is.null(dados)) return(NULL)
    div(
      class = "previsao",
      tags$p("Celebridade prevista"),
      tags$h3(dados$classe),
      tags$p(class = "outras", paste("Também lembra:", paste(dados$outras, collapse = " e "))),
      if (!dados$rosto) {
        tags$p(class = "aviso",
               "Nenhum rosto foi detectado; o modelo usou o centro da foto.")
      }
    )
  })
}

shinyApp(ui, server)
