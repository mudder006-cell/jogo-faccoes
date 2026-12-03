"use strict";
/* ============================================================
   NÉVOA DE GUERRA NA TELA (protótipo 19.6)
   - Camada escura sobre o chão: escura onde nunca se viu, mais leve onde já se viu
     mas não se vê agora, limpa onde se vê. É uma imagem pequena (uma célula da grade
     de visão por ponto), refeita só quando a visão muda.
   - A cada NEVOA.intervalo s (tempo real) refaz a grade (nevoa.js), repinta só os prédios
     cujo "último estado visto" mudou e fecha o painel de inimigo que saiu da visão.
   - Tecla V: "ver tudo" (depuração). Nada disto mexe na simulação.
   (Números provisórios.)
   ============================================================ */
const NEVOA_MS = { ultimo: 0, media: 0, n: 0 };   // medição do custo (ms) da grade + camada escura
function criaCamadaNevoa(reg, geoTerreno, N) {
  const cv = document.createElement("canvas"); cv.width = cv.height = N.n;
  const ctx = cv.getContext("2d"), img = ctx.createImageData(N.n, N.n), tex = new THREE.CanvasTexture(cv);
  tex.generateMipmaps = false; tex.minFilter = THREE.LinearFilter; tex.magFilter = THREE.LinearFilter;
  const malha = new THREE.Mesh(geoTerreno, new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -3, polygonOffsetUnits: -6 }));
  malha.renderOrder = 1; malha.frustumCulled = false;
  const C = { malha, tex, cv, ctx, img };
  C.desenha = () => {
    const d = img.data, on = nevoaOn(N);
    for (let k = 0; k < N.agora.length; k++) {
      const o = k * 4; d[o] = 14; d[o + 1] = 18; d[o + 2] = 28;
      d[o + 3] = !on || N.agora[k] ? 0 : Math.round(255 * (N.jaVisto[k] ? NEVOA.escuroLembrado : NEVOA.escuroNunca));
    }
    ctx.putImageData(img, 0, 0); tex.needsUpdate = true;
  };
  return C;
}
function repintaTodosOsPredios() { for (const e of regiao.edificios) repinta(e); camada.sujo = true; }
/* chamada a cada quadro: só trabalha de vez em quando */
function tickNevoa(agora) {
  if (!nevoa || !partida || !camadaNevoa) return;
  const f = eu(), t0 = performance.now();
  if (agora < nevoa.proximo && !nevoa.forca) return;
  nevoa.proximo = agora + NEVOA.intervalo * 1000; nevoa.forca = false;
  const mud = NEVOA.ligada ? atualizaNevoa(nevoa, partida, f) : [];
  const modo2 = (f && NEVOA.ligada ? 1 : 0) + (nevoaOn(nevoa) ? 2 : 0);
  if (modo2 !== nevoa.modo) {   // ligou, desligou, fundou a facção ou ver-tudo: repinta tudo
    nevoa.modo = modo2; repintaTodosOsPredios(); camadaNevoa.desenha();
  } else {
    for (const e of mud) repinta(e);
    if (nevoa.mudouGrade) camadaNevoa.desenha();
    if (nevoa.mudouZonas) camada.sujo = true;
  }
  if (nevoaOn(nevoa) && contexto && !ptrApertado) {
    if (contexto.tipo === "soldado" && contexto.alvo.faccao !== f && !nevoaSoldadoVisivel(nevoa, contexto.alvo, f)) fechaContexto();
    else if (contexto.tipo === "predio" && mud.includes(contexto.alvo)) desenhaContexto();
  }
  const ms = performance.now() - t0; NEVOA_MS.ultimo = ms; NEVOA_MS.media = (NEVOA_MS.media * NEVOA_MS.n + ms) / (NEVOA_MS.n + 1); NEVOA_MS.n = Math.min(NEVOA_MS.n + 1, 200);
}
function alternaVerTudo() {
  NEVOA.depuracao = !NEVOA.depuracao; if (nevoa) nevoa.forca = true;
  aviso(NEVOA.depuracao ? "Depuração: vendo tudo (névoa de guerra escondida). Tecla V volta." : "Névoa de guerra de volta.", "info", "info");
}
