---
title: Qual celebridade se parece com você?
emoji: 🎬
colorFrom: green
colorTo: gray
sdk: docker
app_port: 7860
pinned: false
short_description: Classificador de rostos entre 40 celebridades (SVM + HOG/LBP)
---

# Qual celebridade se parece com você?

Envie ou tire uma foto e veja qual das 40 celebridades o modelo escolhe.

Projeto da disciplina EST0133 · Introdução à Modelagem de Big Data (UFRN).
O modelo é um SVM polinomial sobre descritores HOG e LBP do rosto recortado, com 74,6% de acurácia nas 240 fotos de teste.
A base de treino é o Celebrity Dataset (`ares1123/celebrity_dataset`, Hugging Face).

A foto enviada é processada no servidor só para a previsão e não é guardada.
A resposta é sempre uma das 40 celebridades do treino; é uma brincadeira de semelhança visual, não uma identificação.

Detalhes de execução local estão em `LEIA-ME.md`.
