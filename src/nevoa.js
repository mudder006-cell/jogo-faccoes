"use strict";
/* ============================================================
   NÉVOA DE GUERRA DO JOGADOR (protótipo 19.6, decidido pelo Renan em 02/12/2026)
   Só a tela do jogador muda: a simulação e a IA das rivais continuam vendo tudo.
   - Tropas inimigas (governo e rivais) só aparecem quando algum soldado seu as vê ou
     quando estão no seu território (zona com controle total seu). Fora disso fica só a
     última posição conhecida (anel que esmaece, de percepcao.js).
   - Prédios e território dos outros mostram o último estado que você viu (dono, dano e
     escombros daquele momento), escurecido; o que nunca foi visto fica escuro e sem dono.
   - O que dá visão: cada soldado seu (o alcance que já tem na percepção, visaoDoSoldado);
     todo prédio seu: 60 m; bases (QG e bases avançadas) e postos com milícia: 200 m;
     prédio alto vê mais longe: +10 m por andar acima do 2º. O território seu também conta.
   - O cálculo é feito numa grade de 24 m, refeita poucas vezes por segundo (a tela chama
     atualizaNevoa), nunca por quadro. Funções puras: não mexem na simulação nem sorteiam.
   - NEVOA.ligada desliga tudo; NEVOA.depuracao (tecla V na tela) mostra tudo.
   (Números provisórios.)
   ============================================================ */
const NEVOA = {
  ligada: true,        // desligada: a tela mostra tudo, como antes do 19.6
  depuracao: false,    // "ver tudo" (tecla V): a névoa fica calculada mas nada é escondido
  celula: 24,          // m: lado da grade de visão
  intervalo: .25,      // s (tempo real): de quanto em quanto a tela refaz a grade
  predio: 60,          // m: visão de todo prédio do jogador
  base: 200,           // m: visão das bases (QG e avançadas) e dos postos com milícia
  andarBase: 2,        // andares que não dão visão extra
  porAndar: 10,        // m a mais por andar acima de andarBase
  escuroNunca: .66,    // opacidade do escuro na área nunca vista
  escuroLembrado: .34  // opacidade do escuro na área já vista, fora da visão agora
};

/* ---------- a grade ---------- */
function criaNevoa(reg) {
  const c = NEVOA.celula, n = Math.ceil(MUNDO / c), zona = new Int16Array(n * n), porZona = reg.zonas.map(() => []);
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const zn = zonaDe(reg, -METADE + (i + .5) * c, -METADE + (j + .5) * c), id = zn ? reg.zonas.indexOf(zn) : -1;
    zona[j * n + i] = id; if (id >= 0) porZona[id].push(j * n + i);
  }
  return { reg, c, n, zona, porZona, agora: new Uint8Array(n * n), jaVisto: new Uint8Array(n * n), mem: new Map(), ativa: false, versao: 0, t: -1 };
}
const nevoaCel = (N, x, z) => Math.min(N.n - 1, Math.max(0, Math.floor((z + METADE) / N.c))) * N.n + Math.min(N.n - 1, Math.max(0, Math.floor((x + METADE) / N.c)));
/* a névoa está escondendo coisas agora? */
const nevoaOn = N => !!N && N.ativa && NEVOA.ligada && !NEVOA.depuracao;

/* alcance de visão (m) de um prédio do jogador; f é o jogador; postos: Set dos prédios com milícia */
function raioDoPredio(P, f, e, postos) {
  const base = e === f.base || e.tipo === "lider" || (postos && postos.has(e));
  const alto = Math.max(0, (e.andares || 1) - NEVOA.andarBase) * NEVOA.porAndar;
  return (base ? NEVOA.base : NEVOA.predio) + alto;
}
function postosComMilicia(P, f) {
  const s = new Set();
  for (const sq of P.esquadroes) if (sq.faccao === f && sq.guarda && ativos(sq).length) s.add(sq.guarda);
  return s;
}
function pintaDisco(N, x, z, r) {
  const c = N.c, n = N.n, i0 = Math.max(0, Math.floor((x - r + METADE) / c)), i1 = Math.min(n - 1, Math.floor((x + r + METADE) / c));
  const j0 = Math.max(0, Math.floor((z - r + METADE) / c)), j1 = Math.min(n - 1, Math.floor((z + r + METADE) / c)), r2 = r * r;
  for (let j = j0; j <= j1; j++) {
    const dz = -METADE + (j + .5) * c - z;
    for (let i = i0; i <= i1; i++) { const dx = -METADE + (i + .5) * c - x; if (dx * dx + dz * dz <= r2) N.agora[j * n + i] = 1; }
  }
}
/* refaz a grade de visão de f (o jogador) e atualiza a memória dos prédios. Devolve a lista de prédios cuja imagem mudou
   (para a tela repintar). N.mudouGrade e N.mudouZonas dizem se o escuro e as zonas precisam ser redesenhados. */
function atualizaNevoa(N, P, f) {
  const mudados = []; N.mudouGrade = false; N.mudouZonas = false;
  if (!f) { N.ativa = false; return mudados; }
  const antes = N.ativa; N.ativa = true; if (!antes) { N.mudouGrade = N.mudouZonas = true; }
  N.t = P.tempo; N.versao++; N.f = f;
  const ag = N.agora, ant = ag.slice(); ag.fill(0);
  for (const zn of P.reg.zonas) if (zn.dono === f) for (const k of N.porZona[P.reg.zonas.indexOf(zn)]) ag[k] = 1;   // território: tudo visível
  // soldados: só o maior alcance de cada célula entra
  const porCel = new Map();
  for (const s of P.soldados) {
    if (s.faccao !== f || s.vida !== "ok") continue;
    const k = nevoaCel(N, s.x, s.z), r = visaoDoSoldado(s), a = porCel.get(k);
    if (!a || r > a.r) porCel.set(k, { x: s.x, z: s.z, r });
  }
  for (const a of porCel.values()) pintaDisco(N, a.x, a.z, a.r);
  const postos = postosComMilicia(P, f);
  for (const e of P.reg.edificios) if (e.dono === f && !e.destruido) pintaDisco(N, e.x, e.z, raioDoPredio(P, f, e, postos));
  for (let k = 0; k < ag.length; k++) { if (ag[k] && !N.jaVisto[k]) { N.jaVisto[k] = 1; N.mudouGrade = true; } if (ag[k] !== ant[k]) N.mudouGrade = true; }
  // memória dos prédios: o que se vê agora vira o "último estado visto"
  for (const e of P.reg.edificios) {
    const m = N.mem.get(e), vis = ag[nevoaCel(N, e.x, e.z)] === 1;
    if (vis || (m && m.dono === f)) {   // prédio que era seu e foi tomado: o jogador é avisado, então o estado novo conta como visto
      const dano = Math.round((e.dano || 0) * 20) / 20, des = !!e.destruido;
      if (!m || m.dono !== e.dono || m.dano !== dano || m.destruido !== des || m.vis !== vis) {
        if (m && m.dono !== e.dono) N.mudouZonas = true;
        if (!m) N.mudouZonas = true;
        N.mem.set(e, { dono: e.dono, dano, destruido: des, t: P.tempo, vis }); mudados.push(e);
      } else m.t = P.tempo;
    } else if (m && m.vis) { m.vis = false; mudados.push(e); }
  }
  return mudados;
}

/* ---------- perguntas (usadas pela tela e pelos testes) ---------- */
const nevoaVisivelPonto = (N, x, z) => !nevoaOn(N) || N.agora[nevoaCel(N, x, z)] === 1;
const nevoaJaVistoPonto = (N, x, z) => !nevoaOn(N) || N.jaVisto[nevoaCel(N, x, z)] === 1;
const nevoaSoldadoVisivel = (N, s, f) => !nevoaOn(N) || s.faccao === f || N.agora[nevoaCel(N, s.x, s.z)] === 1;
/* o esquadrão aparece se é seu ou se algum soldado dele em pé está numa célula visível */
function nevoaEsquadraoVisivel(N, sq, f) {
  if (!nevoaOn(N) || sq.faccao === f) return true;
  for (const s of sq.membros) if (s.vida === "ok" && N.agora[nevoaCel(N, s.x, s.z)] === 1) return true;
  return false;
}
/* como o jogador enxerga o prédio e: { dono, dano, destruido, estado: "agora" | "lembrado" | "nunca" } */
function nevoaPredio(N, e) {
  if (!nevoaOn(N)) return { dono: e.dono, dano: e.dano || 0, destruido: !!e.destruido, estado: "agora" };
  const m = N.mem.get(e);
  if (!m) return { dono: null, dano: 0, destruido: false, estado: "nunca" };
  return { dono: m.dono, dano: m.dano, destruido: m.destruido, estado: m.vis ? "agora" : "lembrado", t: m.t };
}
/* dono do controle total da zona, pelo que o jogador sabe (todos os pontos importantes vistos e do mesmo dono) */
function nevoaDonoDaZona(N, zn) {
  if (!nevoaOn(N)) return zn.dono;
  if (!zn.chaves.length) return null;
  const m0 = N.mem.get(zn.chaves[0]); if (!m0 || !m0.dono) return null;
  for (const k of zn.chaves) { const m = N.mem.get(k); if (!m || m.dono !== m0.dono) return null; }
  return m0.dono;
}
/* todos os pontos importantes da zona estão à vista agora (ou a zona é do jogador)? */
const nevoaZonaVisivel = (N, zn) => !nevoaOn(N) || (zn.chaves.length > 0 && zn.chaves.every(k => N.agora[nevoaCel(N, k.x, k.z)] === 1)) || (!!N.f && zn.dono === N.f);
