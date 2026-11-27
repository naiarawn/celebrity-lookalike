# Qual celebridade se parece com você? (modelo novo)

Cópia do app Shiny do Projeto III com o modelo novo: SVM polinomial sobre HOG + LBP do rosto recortado, com 74,6% de acurácia no teste (o modelo anterior tinha 58,8%).

O app recebe uma foto JPG ou PNG de até 10 MB e mostra a celebridade prevista e as duas seguintes mais parecidas.
A foto é processada na máquina que executa o Shiny; nenhum serviço externo é usado.

Para tirar uma foto, abra o app em um navegador, clique em **Abrir câmera** e permita o acesso quando solicitado. Centralize o rosto, clique em **Tirar foto**, confira a prévia e clique em **Avaliar foto**. A câmera funciona em `localhost` ou em uma página servida via HTTPS.

## Executar

Instale os pacotes no R, caso ainda não os tenha.

```r
install.packages(c("shiny", "workflows", "recipes", "parsnip", "kernlab", "tibble", "base64enc"))
```

Instale as dependências no Python usado pelo app.

```powershell
python -m pip install numpy Pillow scikit-image
```

Com a pasta do app como diretório de trabalho do R, execute a instrução abaixo. Também é possível abrir `app.R` no RStudio e clicar em **Run App**.

```r
shiny::runApp(launch.browser = TRUE)
```

Se o Python com as dependências estiver fora do `PATH`, informe seu caminho antes de abrir o app.

```r
Sys.setenv(SHINY_PYTHON = "C:/caminho/para/python.exe")
```

O app leva alguns segundos para abrir (carrega e prepara o modelo) e cerca de 10 segundos para avaliar cada foto.

## Publicar para testar no celular (Hugging Face Spaces)

O celular só libera a câmera em páginas com HTTPS, então o app precisa estar na internet. O Hugging Face Spaces roda este app de graça, a partir do `Dockerfile` desta pasta.

1. Crie uma conta gratuita em huggingface.co.
2. Crie um Space em huggingface.co/new-space: dê um nome (por exemplo, `qual-celebridade`), escolha **Docker** como SDK e o modelo **Blank**, hardware **CPU basic (free)** e visibilidade **Public**.
3. Na aba **Files** do Space, clique em **+ Add file → Upload files** e envie o conteúdo desta pasta: `app.R`, `Dockerfile`, `README.md`, `LEIA-ME.md`, `extrair_atributos.py`, `extratores.py`, `configuracao.py`, `modelo_final.rds` e a pasta `www` (com `camera.js` e `estilo.css`). Confira se os dois arquivos da `www` ficaram dentro da pasta `www` no Space. O `README.md` desta pasta substitui o do Space e traz a configuração (SDK Docker, porta 7860).
4. A aba **App** mostra *Building* por alguns minutos na primeira vez e depois *Running*.
5. Compartilhe o link direto, que abre melhor no celular: `https://<seu-usuario>-<nome-do-space>.hf.space`. Um QR code desse link facilita para quem está perto.

Pelo terminal, com `pip install huggingface_hub` e um token de escrita do Hugging Face, o envio da pasta é um comando:

```powershell
hf upload <seu-usuario>/<nome-do-space> . . --repo-type=space
```

Observações:

- No celular, **Escolher** permite tirar a foto com o app de câmera ou escolher da galeria, e **Abrir câmera** usa a câmera dentro da página.
- O Space gratuito entra em repouso depois de dois dias sem acesso; o primeiro acesso depois disso leva alguns minutos para acordar.
- Cada previsão leva cerca de 10 segundos. Se várias pessoas avaliarem ao mesmo tempo, as previsões entram em fila.
- As fotos dos visitantes vão para o servidor do Space, são usadas só na previsão e não são guardadas pelo app. Vale avisar quem for testar.

## Arquivos

- `app.R`: interface e previsão.
- `modelo_final.rds`: cópia de `../modelo/modelo_final.rds` (gerado por `../scripts/07_treinar_modelo_final.R`). Foi salvo compacto e é remontado ao abrir o app.
- `extrair_atributos.py`: localiza e recorta o rosto e calcula os 4.655 atributos (HOG + LBP).
- `extratores.py` e `configuracao.py`: cópias de `../scripts/`, para que o app funcione sozinho. Se a configuração mudar, copie de novo os dois arquivos e o modelo.
- `www/`: câmera e estilo.
- `Dockerfile` e `README.md`: configuração do Space no Hugging Face (o `README.md` tem o cabeçalho que o Space lê).

## Como sai o resultado

O extrator localiza o maior rosto com o detector do scikit-image e faz um recorte quadrado justo ao rosto. Se nenhum rosto for encontrado, usa o centro da foto e o app avisa.
O recorte é convertido para tons de cinza em 128 × 128 pixels e vira 1.764 atributos HOG e 2.891 atributos LBP.
O modelo aplica padronização, PCA com 95% da variância, branqueamento e norma 1, e o SVM escolhe uma das 40 classes.
"Também lembra" lista as classes que venceram mais comparações um-contra-um depois da prevista.
