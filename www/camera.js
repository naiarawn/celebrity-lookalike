const abrirCamera = document.getElementById("camera-abrir");
const tirarFoto = document.getElementById("camera-tirar");
const cancelarCamera = document.getElementById("camera-cancelar");
const painelCamera = document.getElementById("camera-painel");
const videoCamera = document.getElementById("camera-video");
const statusCamera = document.getElementById("camera-status");
const campoFoto = document.getElementById("foto");
const progressoFoto = document.getElementById("foto_progress");
const avaliarFoto = document.getElementById("avaliar");

let tentativaCamera = 0;

function atualizarAvaliacao() {
  avaliarFoto.disabled = !painelCamera.hidden || progressoFoto.classList.contains("active");
}

function fecharCamera() {
  tentativaCamera += 1;
  videoCamera.srcObject?.getTracks().forEach((faixa) => faixa.stop());
  videoCamera.srcObject = null;
  painelCamera.hidden = true;
  abrirCamera.hidden = false;
  tirarFoto.disabled = true;
  tirarFoto.hidden = true;
  cancelarCamera.hidden = true;
  statusCamera.textContent = "";
  atualizarAvaliacao();
}

abrirCamera.addEventListener("click", async () => {
  if (!navigator.mediaDevices?.getUserMedia) {
    statusCamera.textContent = "Câmera indisponível nesta janela. Abra o app no navegador ou escolha um arquivo.";
    return;
  }

  const tentativa = ++tentativaCamera;
  painelCamera.hidden = false;
  abrirCamera.hidden = true;
  cancelarCamera.hidden = false;
  tirarFoto.hidden = false;
  statusCamera.textContent = "Aguardando acesso à câmera…";
  atualizarAvaliacao();
  cancelarCamera.focus();

  try {
    const fluxo = await navigator.mediaDevices.getUserMedia({
      audio: false,
      video: { facingMode: "user", width: { ideal: 1280 }, height: { ideal: 960 } },
    });
    if (tentativa !== tentativaCamera) {
      fluxo.getTracks().forEach((faixa) => faixa.stop());
      return;
    }

    videoCamera.srcObject = fluxo;
    await videoCamera.play();
    if (tentativa !== tentativaCamera) return;
    tirarFoto.disabled = false;
    statusCamera.textContent = "Centralize o rosto antes de tirar a foto.";
  } catch (erro) {
    if (tentativa !== tentativaCamera) return;
    fecharCamera();
    statusCamera.textContent = erro.name === "NotAllowedError"
      ? "Acesso à câmera bloqueado. Confira a permissão no navegador ou escolha um arquivo."
      : "Não foi possível abrir a câmera. Verifique se ela está disponível ou escolha um arquivo.";
    abrirCamera.focus();
  }
});

tirarFoto.addEventListener("click", async () => {
  const tentativa = tentativaCamera;
  tirarFoto.disabled = true;

  try {
    const quadro = document.createElement("canvas");
    const escala = Math.min(1, 1280 / Math.max(videoCamera.videoWidth, videoCamera.videoHeight));
    quadro.width = Math.round(videoCamera.videoWidth * escala);
    quadro.height = Math.round(videoCamera.videoHeight * escala);
    quadro.getContext("2d").drawImage(videoCamera, 0, 0, quadro.width, quadro.height);
    const imagem = await new Promise((resolver) => quadro.toBlob(resolver, "image/jpeg", 0.92));
    if (tentativa !== tentativaCamera) return;
    if (!imagem) throw new Error("A captura não gerou uma imagem.");

    const envio = new DataTransfer();
    envio.items.add(new File([imagem], "foto-da-camera.jpg", { type: "image/jpeg" }));
    campoFoto.files = envio.files;
    fecharCamera();
    campoFoto.dispatchEvent(new Event("change", { bubbles: true }));
    atualizarAvaliacao();
    abrirCamera.focus();
  } catch {
    if (tentativa !== tentativaCamera) return;
    tirarFoto.disabled = false;
    statusCamera.textContent = "Não foi possível capturar a foto. Tente novamente ou escolha um arquivo.";
  }
});

cancelarCamera.addEventListener("click", () => {
  fecharCamera();
  abrirCamera.focus();
});
campoFoto.addEventListener("change", () => {
  if (!painelCamera.hidden) fecharCamera();
});
new MutationObserver(atualizarAvaliacao).observe(progressoFoto, {
  attributes: true,
  attributeFilter: ["class"],
});
window.addEventListener("pagehide", fecharCamera);
