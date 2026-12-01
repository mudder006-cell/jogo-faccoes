"use strict";
/* ============================================================
   MANDATOS E SEGURAR TERRITÓRIO (protótipo 19.5)
   A ordem do batalhão vira um mandato: o esquadrão cumpre dentro da área da ordem,
   sai só com coleira e prestando contas.
   - Coleira: socorrer ou perseguir só até 250 m além da área da ordem; passou disso
     ou o inimigo fugiu, volta ao setor. Na perseguição não toma prédio fora da área.
     Esquadrão sem ordem de batalhão (manual ou livre) continua como antes.
   - Recarregar sem largar o posto, nesta ordem: (1) o veículo de carga do batalhão
     leva a munição ao posto; (2) troca com outro esquadrão livre do mesmo mandato;
     (3) deixa no posto os 2 soldados com mais munição e o resto vai à base.
   - Assalto toma, guarnição segura: cada ponto importante tomado ganha 1 esquadrão
     segurando, até um teto pelo jeito da facção (TETO_GUARNICAO: personalidade da rival ou
     postura do batalhão; agressivo com 2 esquadrões não deixa guarnição). Quem segura fica em guarnição
     no ponto, com coleira de 150 m para cobrir os pontos perto. Zona tomada: cada
     esquadrão fica num ponto importante (a ordem continua "tomar").
   - Prestar contas: avisos de por que largou o posto e o papel de cada esquadrão.
   - Guarnição fixa nas bases: QG com 4 soldados, base avançada com 3 (ver GUARDA_BASE no fim).
   (Números provisórios.)
   ============================================================ */
const MANDATO = {
  coleira: 250,              // socorrer ou perseguir só até aqui além da área da ordem
  coleiraGuarnicao: 150,     // quem segura um ponto cobre os pontos até aqui dele
  areaFrente: 150,           // "área" da frente: até aqui dos pontos da borda
  areaAvancar: 150,          // "área" do avanço: até aqui dos prédios da facção alvo
  fugiuDepoisDe: 40,         // "o inimigo fugiu": depois de 40 s de perseguição a distância não caiu 10%
  fugiuRazao: .9,
  fugiuLonge: 120,           // (e continua a mais de 120 m)
  perseguicaoMax: 240,       // nenhuma perseguição passa de 240 s (4 h de jogo)
  ignoraAlvo: 90,            // depois de largar um inimigo, não volta a persegui-lo por 90 s
  esperaVeiculo: 300,        // espera pelo veículo de carga no posto: até 300 s (5 h de jogo)
  esperaTroca: 300,          // espera pelo esquadrão que vai cobrir o posto: até 300 s
  maxCobertura: 12 * HORA,   // quem cobre um posto solta depois de 12 h de jogo
  soldadosNoPosto: 2, minimoMunicaoPosto: .3,   // deixa no posto os 2 com mais munição (pelo menos 30% da carga)
  maxGuarda: 12 * HORA,      // a dupla do posto vira esquadrão comum se o resto não volta em 12 h de jogo
  esperaReforco: 2 * HORA,   // 1 guarnição por ponto tomado (até metade dos esquadrões); esquadrão sozinho espera reforço até 2 h e depois avança (eram 6 h: as rivais, quase sempre com 1 ou 2 esquadrões, travavam)
  avisaACada: 60,
  noPosto: 70,               // "está no posto" = centro a menos de 70 m do posto
  juntaDupla: 60,            // o esquadrão junta a dupla quando chega a menos de 60 m dela
  entregaRaio: 150,          // o veículo só entrega a quem está a menos de 150 m dele
  coberturaMunicao: .5,      // quem cobre precisa de mais de 50% da munição
  coberturaInteiro: .8,      // e de pelo menos 80% do maior tamanho que o esquadrão já teve (sem baixas relevantes)
  preferenciaReacao: 300,    // a reação rápida ganha 300 m de vantagem na escolha de quem cobre
  bloqueioRev: 300,          // depois de falhar, o veículo ou a troca não é tentado de novo por 300 s
  // importância do ponto (para escolher "o mais importante" a segurar)
  importancia: { governo: 5, cidadela: 5, quartel: 4, lider: 4, hospital: 3, delegacia: 3, caixadagua: 3, posto: 2, mesquita: 2, escola: 2 }
};
const importanciaDe = e => MANDATO.importancia[e.tipo] || 1;

/* ---------- a ordem do esquadrão e a coleira ---------- */
/* a tarefa (ordem do batalhão) do esquadrão; null se for manual ou livre (sem coleira) */
function tarefaDoEsquadrao(P, sq) {
  const b = sq.bat;
  if (!b || b.dissolvido || !sq.missao || sq.fixo || sq.tarefa == null || !organizada(sq.faccao)) return null;
  return (b.tarefas || []).find(t => t.o.id === sq.tarefa) || null;
}
/* (x, z) está a no máximo "margem" m da área da ordem? */
function pertoDaArea(P, sq, t, x, z, margem) {
  const o = t.o, m = sq.missao;
  if (m && m.tipo === "guarnicao" && m.alvo) return Math.hypot(m.alvo.x - x, m.alvo.z - z) <= margem;
  const noZona = zn => zonaDe(P.reg, x, z) === zn || zn.edificios.some(e => Math.hypot(e.x - x, e.z - z) <= margem);
  if (o.tipo === "frente") {
    const pts = t.setor.pts;
    return pts.length ? pts.some(p => Math.hypot(p.e.x - x, p.e.z - z) <= MANDATO.areaFrente + margem) : noZona(sq.bat.base.zona);
  }
  if (o.tipo === "avancar") { let ok = false; P.reg.oc.edificiosPerto(x, z, MANDATO.areaAvancar + margem, e => { if (e.dono === o.alvo) ok = true; }); return ok; }
  return noZona(o.tipo === "proteger" || o.tipo === "tomar" ? o.alvo : sq.bat.base.zona);
}
/* além da coleira: 250 m da área da ordem (150 m do ponto, para quem segura um ponto) */
function foraDaColeira(P, sq, x, z) {
  const t = tarefaDoEsquadrao(P, sq); if (!t) return false;
  return !pertoDaArea(P, sq, t, x, z, sq.missao.tipo === "guarnicao" ? MANDATO.coleiraGuarnicao : MANDATO.coleira);
}
/* fora da área da ordem (sem folga): onde a perseguição não pode tomar prédio */
function foraDaArea(P, sq, x, z) {
  const t = tarefaDoEsquadrao(P, sq); if (!t) return false;
  return !pertoDaArea(P, sq, t, x, z, 0);
}
/* perseguindo (ou socorrendo): esquadrão com ordem do batalhão indo a um ponto em "ataque" (ordem de avançar sem prédio alvo) */
/* não toma prédio fora da área da ordem: perseguindo, ou com ordem de proteger ou segurar frente (também ao ir retomar um posto) */
const semTomarFora = (P, sq) => { if (cacaComColeira(P, sq)) return true; const t = tarefaDoEsquadrao(P, sq); return !!t && (t.o.tipo === "proteger" || t.o.tipo === "frente"); };
/* pode tomar este prédio ao passar ou chegar a um ponto? Quem tem ordem do batalhão só toma dentro da área; exceção: quem segura um ponto retoma prédio que era nosso a até 150 m dele */
function tomadaPermitida(P, sq, e) {
  if (!tarefaDoEsquadrao(P, sq)) return true;
  const m = sq.missao;
  if (m.tipo === "guarnicao" && m.alvo && e.donoAnterior === sq.faccao && Math.hypot(m.alvo.x - e.x, m.alvo.z - e.z) <= MANDATO.coleiraGuarnicao) return true;
  return !foraDaArea(P, sq, e.x, e.z);
}
const cacaComColeira = (P, sq) => (!!sq.caca || (sq.ordem && sq.ordem.tipo === "avancar" && !sq.ordem.alvo && !!sq.ordem.destino)) && !!tarefaDoEsquadrao(P, sq);
/* aviso para o jogador de que o batalhão largou o posto ou o mandato (no máximo 1 por minuto por esquadrão e motivo) */
function prestaContas(P, sq, motivo, extra) {
  const k = motivo + (extra && extra.chave || "");
  if (sq.avisouMandato && sq.avisouMandato.k === k && P.tempo - sq.avisouMandato.t < MANDATO.avisaACada) return;
  sq.avisouMandato = { k, t: P.tempo };
  avisa(P, "mandato", Object.assign({ sq, b: sq.bat, motivo }, extra || {}));
}

/* ---------- perseguição: quando soltar ---------- */
function motivoDeSoltarCaca(P, sq) {
  const c = sq.caca, o = c.alvo; if (!tarefaDoEsquadrao(P, sq)) return null;
  const [x, z] = centroDoEsquadrao(o);
  if (foraDaColeira(P, sq, x, z)) return "passou do limite";
  const dur = P.tempo - c.desde;
  if (dur > MANDATO.perseguicaoMax) return "perseguição longa demais";
  const [sx, sz] = centroDoEsquadrao(sq), d = Math.hypot(x - sx, z - sz);
  if (dur > MANDATO.fugiuDepoisDe && d > MANDATO.fugiuLonge && d > c.d0 * MANDATO.fugiuRazao) return "fugiu";
  return null;
}
/* para onde está e volta ao setor (as missões mandam o esquadrão de volta); não persegue o mesmo inimigo por um tempo */
function voltaAoSetor(P, sq, o, motivo) {
  sq.caca = null; sq.ignora = { alvo: o, ate: P.tempo + MANDATO.ignoraAlvo };
  ordenaSegurar(P, sq);
  prestaContas(P, sq, "voltou", { o, porque: motivo });
}
/* a perseguição ou o socorro é proibido por coleira? */
function cacaProibida(P, sq, o, x, z) {
  if (sq.ignora && sq.ignora.alvo === o && P.tempo < sq.ignora.ate) return true;
  return foraDaColeira(P, sq, x, z);
}

/* ---------- recarregar sem largar o posto ---------- */
function postoDe(P, sq) {
  const [x, z] = centroDoEsquadrao(sq);
  let e = sq.guarda && sq.guarda.dono === sq.faccao ? sq.guarda : null;
  if (!e) { let md = 90; P.reg.oc.edificiosPerto(x, z, 90, o => { if (o.dono === sq.faccao) { const d = Math.hypot(o.x - x, o.z - z); if (d < md) { md = d; e = o; } } }); }
  return { x, z, e };
}
const paraNoPosto = (P, sq) => { if (sq.estado === "andando") ordenaSegurar(P, sq); return true; };
const noPosto = (P, o, p) => { const [x, z] = centroDoEsquadrao(o); return Math.hypot(x - p.x, z - p.z) < MANDATO.noPosto && !o.combate && o.estado !== "andando"; };
/* o que o esquadrão precisa em caixas: balas (por tipo) e suprimento */
function querDoEsquadrao(sq) {
  const q = {};
  for (const s of ativos(sq)) {
    if (s.arma) { const falta = cargaDe(s) - s.municao; if (falta > 0) { const k = "cx-" + MUNICAO_DA[s.arma]; q[k] = (q[k] || 0) + falta; } }
    const cs = cargaSuprimento(s); if (cs && cs - (s.suprimentos || 0) > 0) q["cx-suprimento"] = (q["cx-suprimento"] || 0) + cs - (s.suprimentos || 0);
  }
  return q;
}
/* (1) pede ao veículo de carga do batalhão que leve a munição ao posto */
function pedeVeiculo(P, sq, posto) {
  const b = sq.bat, fac = sq.faccao; if (!posto.e || !b) return null;
  const vs = (fac.veiculos || []).filter(v => v.bat === b && v.motorista && v.motorista.vida === "motorista" && v.estado !== "abandonado");
  if (!vs.some(v => !v.plano && !v.rota)) return null;   // nenhum livre agora
  const quer = querDoEsquadrao(sq);
  if (!Object.keys(quer).length || !(temAlgo(b, quer) || temAlgo(fac, quer))) return null;
  const p = { sq, e: posto.e, quer, desde: P.tempo, v: null, entregue: false, falhou: false, cancelado: false };
  b.pedidosPosto = (b.pedidosPosto || []).filter(o => !o.entregue && !o.falhou && !o.cancelado && ativos(o.sq).length);
  b.pedidosPosto.push(p);
  return p;
}
/* o veículo livre pega o primeiro pedido de entrega no posto do batalhão (chamado em planejaViagem) */
function pedidoDePosto(P, v) {
  const b = v.bat, fac = v.faccao; if (!b || !b.pedidosPosto) return false;
  const p = b.pedidosPosto.find(o => !o.v && !o.entregue && !o.falhou && !o.cancelado && ativos(o.sq).length && o.e.dono === fac);
  if (!p) return false;
  const de = temAlgo(b, p.quer) ? b : temAlgo(fac, p.quer) ? fac : null;
  if (!de) { p.falhou = true; return false; }
  p.v = v;
  vaiPlano(P, v, { de: de === b ? b.base : fac.base, deEst: de, para: p.e, quer: p.quer, motivo: "posto", pedido: p });
  return true;
}
/* o veículo chegou ao posto: enche a munição e os suprimentos de quem está lá; o que sobrar volta à base */
function entregaNoPosto(P, v, pl) {
  const p = pl.pedido, sq = p.sq; v.estado = "parado"; v.em = pl.para; v.plano = null;
  const [x, z] = centroDoEsquadrao(sq);
  if (!ativos(sq).length || Math.hypot(x - v.x, z - v.z) > MANDATO.entregaRaio) { p.falhou = true; return; }
  const l = [v.carga];
  for (const s of ativos(sq)) {
    if (s.arma) { const falta = Math.floor(cargaDe(s) - s.municao); if (falta > 0) s.municao += tiraMunicao(l, MUNICAO_DA[s.arma], falta); }
    abasteceSuprimentos(s, l);
  }
  p.entregue = true;
  avisa(P, "entregaposto", { v, sq });
}
/* (2) outro esquadrão livre do mesmo mandato cobre o posto */
function achaCobertura(P, sq, posto) {
  let melhor = null, nota = Infinity;
  for (const o of esquadroesDe(P, sq.bat)) {
    if (o === sq || o.tarefa !== sq.tarefa || o.combate || o.cobre || o.rev || o.guardaDoPosto || o.voltaPosto || o.fixo || o.indoABase) continue;
    if (forca(o) < MINIMO_PARA_LUTAR || semArma(o) || precisaRecarregar(o, P) || municaoMedia(o) <= MANDATO.coberturaMunicao || ativos(o).length < MANDATO.coberturaInteiro * Math.max(o.maior || 0, ativos(o).length)) continue;
    if (o.missao && o.missao.tipo === "guarnicao") continue;   // quem segura outro ponto não larga o seu
    const [ox, oz] = centroDoEsquadrao(o), d = Math.hypot(ox - posto.x, oz - posto.z); if (d > 900) continue;
    const n = d - (o.missao && o.missao.tipo === "reacao" ? MANDATO.preferenciaReacao : 0);   // a reação rápida é a reserva natural
    if (n < nota) { nota = n; melhor = o; }
  }
  return melhor;
}
/* quem cobre o posto: vai e fica até o dono voltar (chamado em pensaMissao; devolve true se está cobrindo) */
function cobrePosto(P, o) {
  const c = o.cobre, de = c.de;
  if (!ativos(de).length || o.fixo || o.tarefa !== c.tarefa || P.tempo - c.desde > MANDATO.maxCobertura || forca(o) < MINIMO_PARA_LUTAR || precisaRecarregar(o, P)) { o.cobre = null; return false; }
  if (!noPosto(P, o, c) && o.estado !== "andando") {
    const mm = o.missao; o.caca = null;
    if (c.e && c.e.dono === o.faccao) ordenaPredio(P, o, c.e, "defesa"); else ordenaPonto(P, o, c.x, c.z, "defesa");
    o.missao = mm;
  }
  return true;
}
/* (3) deixa no posto os 2 soldados com mais munição; o resto vai à base */
function deixaNoPosto(P, sq, posto) {
  const todos = ativos(sq);
  const l = todos.filter(s => s.arma && !s.pedido && s.municao >= cargaDe(s) * MANDATO.minimoMunicaoPosto);
  if (l.length < MANDATO.soldadosNoPosto || todos.length - MANDATO.soldadosNoPosto < 1) return false;
  l.sort((a, c) => (c.municao / cargaDe(c)) - (a.municao / cargaDe(a)) || ((a === sq.lider) - (c === sq.lider)));
  const fica = l.slice(0, MANDATO.soldadosNoPosto);
  let g = sq.slotGuarda && !ativos(sq.slotGuarda).length ? sq.slotGuarda : null;
  if (g) { g.x = posto.x; g.z = posto.z; g.estado = "parado"; g.guarda = null; g.rota = null; g.alvo = null; g.combate = false; g.ordem = { tipo: "segurar" }; moveSoldado(P, fica[0], g); }
  else { g = moveSoldado(P, fica[0], "novo"); sq.slotGuarda = g; }
  for (const s of fica.slice(1)) moveSoldado(P, s, g);
  g.lider = fica[0]; g.bat = sq.bat; g.postura = sq.postura; g.maior = fica.length; g.missao = null; g.tarefa = sq.tarefa; g.caca = null;
  g.guardaDoPosto = { de: sq, desde: P.tempo };
  if (posto.e && posto.e.dono === sq.faccao) { g.guarda = posto.e; g.estado = "guarnição"; g.x = posto.e.x; g.z = posto.e.z; for (const s of ativos(g)) s.dentro = posto.e; }
  posicionaNoLugar(P, g);
  sq.guardaPosto = g;
  sq.voltaPosto = { x: posto.x, z: posto.z, e: posto.e, guarda: g, ate: P.tempo + MANDATO.maxGuarda };
  prestaContas(P, sq, "dupla", { g, n: fica.length });
  return true;
}
/* o esquadrão decide como recarregar sem largar o posto. Devolve true se ficou no posto esperando; false se vai à base
   (com os 2 soldados deixados no posto, se for o caso). c: { recarregar, soRecarga, alvo } */
function seguraPosto(P, sq, c) {
  if (!tarefaDoEsquadrao(P, sq) || sq.guardaDoPosto) return false;
  if (forca(sq) < MINIMO_PARA_LUTAR || semArma(sq)) return false;   // quase morto ou sem arma: vai inteiro
  if (sq.estado === "andando" && sq.ordem.alvo === c.alvo) return false;   // já a caminho da base
  const posto = postoDe(P, sq), r = sq.rev;
  if (r) {
    if (r.tipo === "veiculo") {
      const p = r.pedido;
      if (!p.entregue && !p.falhou && !p.cancelado && P.tempo - r.desde < MANDATO.esperaVeiculo) return paraNoPosto(P, sq);
      p.cancelado = true; sq.rev = null; sq.semVeiculoAte = P.tempo + MANDATO.bloqueioRev;   // entregou e ainda falta (ou falhou): segue para a troca ou a dupla
      if (!p.entregue) prestaContas(P, sq, "semveiculo");
    } else {
      const o = r.cobertura;
      if (r.indo) return false;
      if (o.cobre && o.cobre.de === sq && ativos(o).length && P.tempo - r.desde < MANDATO.esperaTroca) {
        if (noPosto(P, o, o.cobre)) { r.indo = true; sq.voltaPosto = { x: posto.x, z: posto.z, e: posto.e, cobertura: o, ate: P.tempo + MANDATO.maxCobertura }; prestaContas(P, sq, "troca", { o, chave: "vai" }); return false; }
        return paraNoPosto(P, sq);
      }
      if (o.cobre && o.cobre.de === sq) o.cobre = null;
      sq.rev = null; sq.semTrocaAte = P.tempo + MANDATO.bloqueioRev;
    }
  }
  if (c.soRecarga && c.recarregar && P.tempo >= (sq.semVeiculoAte || 0)) {
    const p = pedeVeiculo(P, sq, posto);
    if (p) { sq.rev = { tipo: "veiculo", pedido: p, desde: P.tempo }; prestaContas(P, sq, "veiculo"); return paraNoPosto(P, sq); }
  }
  if (P.tempo >= (sq.semTrocaAte || 0)) {
    const o = achaCobertura(P, sq, posto);
    if (o) {
      o.cobre = { de: sq, x: posto.x, z: posto.z, e: posto.e, desde: P.tempo, tarefa: sq.tarefa };
      sq.rev = { tipo: "troca", cobertura: o, desde: P.tempo };
      prestaContas(P, sq, "troca", { o, chave: "espera" });
      return paraNoPosto(P, sq);
    }
  }
  c.tentou = true;
  if (c.soRecarga && deixaNoPosto(P, sq, posto)) c.dupla = true;
  return false;
}
function fimRevezamento(P, sq) {
  const r = sq.rev; if (!r) return;
  sq.rev = null;
  if (r.tipo === "veiculo") r.pedido.cancelado = true;
  else if (!r.indo && r.cobertura.cobre && r.cobertura.cobre.de === sq) r.cobertura.cobre = null;
}
/* a dupla deixada no posto: segura até o esquadrão voltar; se ele cai ou demora demais, vira esquadrão comum */
function guardaDoPosto(P, g) {
  const gp = g.guardaDoPosto, de = gp.de;
  if (g.fixo || !ativos(de).length || de.guardaPosto !== g || P.tempo - gp.desde > MANDATO.maxGuarda) { g.guardaDoPosto = null; if (de.guardaPosto === g) { de.guardaPosto = null; de.voltaPosto = null; } return false; }
  if (g.estado === "andando") ordenaSegurar(P, g);
  return true;
}
/* o esquadrão recarregou: volta ao posto, onde se junta à dupla ou rende a cobertura. Devolve true se está voltando. */
function voltaAoPosto(P, sq) {
  const v = sq.voltaPosto, g = v.guarda, o = v.cobertura;
  const fim = () => { sq.voltaPosto = null; if (o && o.cobre && o.cobre.de === sq) o.cobre = null; };
  if (g) {
    if (!ativos(g).length || g.guardaDoPosto == null || g.guardaDoPosto.de !== sq) { fim(); sq.guardaPosto = null; return false; }
    [v.x, v.z] = centroDoEsquadrao(g);
  }
  if (P.tempo > v.ate) { fim(); if (g) { g.guardaDoPosto = null; sq.guardaPosto = null; } return false; }
  const [x, z] = centroDoEsquadrao(sq), d = Math.hypot(v.x - x, v.z - z);
  if (d < MANDATO.juntaDupla && !sq.combate && (!g || !g.combate)) {
    if (g) { for (const s of ativos(g).slice()) { if (ativos(sq).length >= BATALHAO.tamanhoEsquadrao) break; moveSoldado(P, s, sq); } g.guardaDoPosto = null;   // quem não cabe (esquadrão cheio) fica como esquadrão comum
      sq.guardaPosto = null; sq.maior = Math.max(sq.maior || 0, ativos(sq).length); avisa(P, "reuniu", { sq, g }); }
    fim(); return false;
  }
  if (sq.estado === "andando") return true;
  const mm = sq.missao; sq.caca = null;
  if (!g && v.e && v.e.dono === sq.faccao) ordenaPredio(P, sq, v.e, "defesa"); else ordenaPonto(P, sq, v.x, v.z, "defesa");
  sq.missao = mm;
  return true;
}

/* ---------- assalto toma, guarnição segura ---------- */
/* pontos importantes que o batalhão já tem na área da ordem (mais importantes primeiro) */
function pontosTomados(P, b, o) {
  const fac = b.faccao, l = [];
  if (o.tipo === "tomar") { for (const e of o.alvo.chaves) if (e.dono === fac) l.push(e); }
  else for (const zn of P.reg.zonas) for (const e of zn.chaves) if (e.dono === fac && e.donoAnterior === o.alvo) l.push(e);
  return l.sort((x, y) => importanciaDe(y) - importanciaDe(x));
}
const inteiro = sq => 1 - ativos(sq).length / Math.max(sq.maior || 0, BATALHAO.tamanhoEsquadrao, ativos(sq).length);   // 0 = inteiro; sobe com as baixas
const temFuncao = (sq, ...fs) => ativos(sq).some(s => fs.includes(s.funcao));
/* quem tem AR ou engenheiro ou está mais ferido segura; quem tem AT ou granadeiro e está inteiro assalta */
function notaDeSegurar(sq) { return (temFuncao(sq, "metralhador") ? 2 : 0) + (temFuncao(sq, "engenheiro") ? 2 : 0) + inteiro(sq) * 4 + (sq.papel === "segura" ? 1.5 : 0); }
function notaDeAssaltar(sq) { return (temFuncao(sq, "antitanque", "granadeiro") ? 2 : 0) + (inteiro(sq) < .15 ? 1 : 0) + (sq.papel === "assalta" ? .5 : 0); }
/* divide os esquadrões de uma ordem "tomar" ou "avancar" em guarnição (segura um ponto) e assalto (segue tomando). Devolve o assalto. */
function distribuiPapeis(P, b, t) {
  // milícia (Renan 30/11): o assalto não segura mais; quem tomou um ponto só espera a milícia chegar (esperaMilicia) e segue
  for (const sq of t.sqs) { sq.papel = "assalta"; sq.pontoGuarnicao = null; }
  return t.sqs;
}
/* missão do esquadrão que segura um ponto: fica em guarnição nele; cobre os pontos perto (150 m) e retoma o que perder */
function missaoGuarnicao(P, sq) {
  const e = sq.missao.alvo, fac = sq.faccao;
  if (e.dono !== fac) { if (podeTomar(P, fac, e) && daPraTomar(P, sq, e)) ordenaPredio(P, sq, e, "ataque"); return; }
  let perdido = null, md = MANDATO.coleiraGuarnicao;
  for (const o of e.zona.chaves) {
    if (o === e || o.dono === fac || o.donoAnterior !== fac) continue;
    const d = Math.hypot(o.x - e.x, o.z - e.z);
    if (d < md && podeTomar(P, fac, o) && daPraTomar(P, sq, o)) { md = d; perdido = o; }
  }
  if (perdido) { ordenaPredio(P, sq, perdido, "ataque"); return; }
  if (!(sq.estado === "guarnição" && sq.guarda === e)) { const m = sq.missao; ordenaPredio(P, sq, e, "defesa"); sq.missao = m; }
}

/* a ordem do jogador (ou outra ordem do batalhão) encerra o revezamento: solta a troca, a cobertura, o veículo e a dupla do posto */
function soltaMandato(sq) {
  const r = sq.rev;
  if (r) { sq.rev = null; if (r.tipo === "veiculo") r.pedido.cancelado = true; else if (r.cobertura.cobre && r.cobertura.cobre.de === sq) r.cobertura.cobre = null; }
  if (sq.voltaPosto) { const o = sq.voltaPosto.cobertura; if (o && o.cobre && o.cobre.de === sq) o.cobre = null; sq.voltaPosto = null; }
  if (sq.guardaPosto) { sq.guardaPosto.guardaDoPosto = null; sq.guardaPosto = null; }
  sq.cobre = null;
  const gp = sq.guardaDoPosto;
  if (gp) { if (gp.de.guardaPosto === sq) { gp.de.guardaPosto = null; gp.de.voltaPosto = null; } sq.guardaDoPosto = null; }
}
/* lugares livres no esquadrão (6 menos a dupla que ficou no posto) */
const lugaresDoEsquadrao = sq => BATALHAO.tamanhoEsquadrao - (sq.guardaPosto ? ativos(sq.guardaPosto).length : 0);

/* quantos esquadrões podem segurar: fração do batalhão pelo jeito da facção (rival: personalidade; jogador: postura do batalhão),
   arredondada para baixo, no mínimo 1 quando há 2 ou mais esquadrões */
const TETO_GUARNICAO = { agressiva: 1 / 3, oportunista: 1 / 2, comerciante: 1 / 2, defensiva: 2 / 3, agressivo: 1 / 3, equilibrado: 1 / 2, cauteloso: 2 / 3 };
function tetoDeGuarnicao(b, n) {
  const f = b.faccao, fr = TETO_GUARNICAO[f.jogador ? (b.postura || "equilibrado") : (f.personalidade || "oportunista")] || 1 / 2;
  // 19.5: mínimo 1 só para quem não é agressivo (a agressiva/postura agressiva com 2 esquadrões assalta com os dois)
  return n >= 2 ? Math.max(fr < 1 / 2 ? 0 : 1, Math.floor(n * fr + 1e-9)) : 0;
}

/* ---------- milícia (19.5, decisão do Renan 30/11/2026): tropa separada que guarda as bases e os pontos importantes tomados ----------
   Jogador e rivais (não o governo). Salário $ 2,50/h, só fuzil nível I, recrutada à parte (não sai da reserva nem dos recrutas dos
   batalhões), sem batalhão, sem promoção e sem trocar de arma. QG 4, base avançada 3, ponto importante 2. Os milicianos andam até o
   posto e podem ser atacados no caminho. Posto perdido: os sobreviventes voltam ao QG (podem passar do número ali) e vão para o próximo
   posto vago. (Números provisórios.) */
const GUARDA_BASE = { qg: 4, avancada: 3, ponto: 2, ocupaSe: 40, reemite: 30 };
const MILICIA = { custo: 250, salario: 2.5, cada: .25 * HORA, limite: 24, reserva: 200, esperaMax: 5 * HORA, graca: 30, rendaMin: 5, caixaMin: 450 };   // recruta sozinha só com caixa > $ 450 e renda por hora > $ 5 (jogador e rivais); antes da 1ª hora fechada (rendaHora indefinido) ninguém recruta sozinho
/* postos da milícia: bases e pontos importantes que a facção tem (bases primeiro, depois os pontos mais importantes) */
function postosDeMilicia(P, fac) {
  const bases = basesDe(P, fac), l = bases.slice();
  const pontos = []; for (const zn of P.reg.zonas) for (const e of zn.chaves) if (e.dono === fac && !bases.includes(e)) pontos.push(e);
  pontos.sort((a, c) => importanciaDe(c) - importanciaDe(a));
  return l.concat(pontos);
}
const guardaPedida = (fac, post) => post === fac.base ? GUARDA_BASE.qg : post.tipo === "lider" ? GUARDA_BASE.avancada : GUARDA_BASE.ponto;
const esquadraoDaGuarda = (fac, post) => (fac.guardas || []).find(q => q.guardaBase === post) || null;
const soldadosDaGuarda = (fac, post) => { const g = esquadraoDaGuarda(fac, post); return g ? ativos(g).length : 0; };
/* soldados já a caminho do posto (cada grupo num esquadrão temporário `vaiGuarda`) */
const aCaminhoDaGuarda = (P, fac, post) => P.esquadroes.reduce((n, q) => n + (q.faccao === fac && q.vaiGuarda === post && !q.livreVolta ? ativos(q).length : 0), 0);
const faltaGuarda = (P, fac, post) => guardaPedida(fac, post) - soldadosDaGuarda(fac, post) - aCaminhoDaGuarda(P, fac, post);
const daGuarda = s => !!s.milicia;
const totalMilicia = (P, fac) => P.soldados.reduce((n, s) => n + (s.faccao === fac && s.milicia && ["ok", "ferido", "tratando", "fila"].includes(s.vida) ? 1 : 0), 0);
const pedidoDeMilicia = (P, fac) => postosDeMilicia(P, fac).reduce((n, p) => n + guardaPedida(fac, p), 0);
function poeNaGuarda(P, s, post) {
  const fac = s.faccao; fac.guardas = fac.guardas || [];
  if (soldadosDaGuarda(fac, post) >= guardaPedida(fac, post) && post !== fac.base) return mandaParaGuarda(P, s, fac.base);   // posto cheio: vai ao QG
  let g = esquadraoDaGuarda(fac, post);
  if (!g) { g = novoEsquadrao(P, fac, post, null, { nome: "Milícia " + (post === fac.base ? "do QG" : "de " + (post.zona ? post.zona.nome : "posto")) }); g.guardaBase = post; fac.guardas.push(g); }
  moveSoldado(P, s, g);
  g.guarda = post; g.estado = "guarnição"; g.x = post.x; g.z = post.z; for (const m of ativos(g)) m.dentro = post;
  posicionaNoLugar(P, g);
  return g;
}
/* o soldado ANDA até o posto (num esquadrão temporário que pode ser atacado no caminho); ao chegar entra na guarda */
function mandaParaGuarda(P, s, post, livreVolta) {
  if (Math.hypot(s.x - post.x, s.z - post.z) < GUARDA_BASE.ocupaSe) return poeNaGuarda(P, s, post);
  const t = moveSoldado(P, s, "novo"); t.nome = livreVolta ? "Milícia voltando ao QG" : "A caminho do posto"; t.vaiGuarda = post; t.livreVolta = !!livreVolta; t.manual = true; t.bat = null;
  t.estado = "parado"; t.x = s.x; t.z = s.z; ordenaPredio(P, t, post, "defesa");
  return t;
}
/* decisão do esquadrão temporário (chamado em pensaMissao) */
function andaParaGuarda(P, sq) {
  const post = sq.vaiGuarda, fac = sq.faccao;
  if (!ativos(sq).length) { sq.vaiGuarda = null; return; }
  if (sq.combate) return;
  const [x, z] = centroDoEsquadrao(sq);
  const chegou = Math.hypot(post.x - x, post.z - z) < GUARDA_BASE.ocupaSe || (sq.estado === "guarnição" && sq.guarda === post);
  if (!sq.livreVolta && (!postosDeMilicia(P, fac).includes(post) || soldadosDaGuarda(fac, post) >= guardaPedida(fac, post))) {   // posto perdido ou completo: volta ao QG
    sq.vaiGuarda = fac.base; sq.livreVolta = true; sq.estado = "parado"; ordenaPredio(P, sq, fac.base, "defesa"); return;
  }
  if (chegou) { sq.vaiGuarda = null; for (const s of ativos(sq).slice()) poeNaGuarda(P, s, post); return; }
  if (sq.estado !== "andando") ordenaPredio(P, sq, post, "defesa");
}
/* volta à reserva de quem não é milícia (curado que não cabe); milícia vai ao QG */
function devolveAReserva(P, fac, l) {
  const bases = basesDe(P, fac);
  for (const s of l.slice()) {
    const sq = s.sq; if (sq) sq.membros = sq.membros.filter(m => m !== s);
    s.sqAntes = sq; s.sq = null; s.dentro = null;
    if (s.milicia && fac.base) { s.vida = "ok"; mandaParaGuarda(P, s, fac.base, true); continue; }
    s.vida = "reserva"; s.esperaEm = fac.base || bases[0] || null; if (s.esperaEm) { s.x = s.esperaEm.x; s.z = s.esperaEm.z; } fac.reserva.push(s);
  }
}
/* regra única (jogador e rivais) de recrutar sozinha: caixa acima de $ 450 E renda por hora acima de $ 5 (a renda é a da última hora fechada; na primeira hora ninguém recruta) e abaixo do limite de 24 */
const podeRecrutarMilicia = (P, fac) => fac.recursos.dinheiro > MILICIA.caixaMin && fac.rendaHora > MILICIA.rendaMin && totalMilicia(P, fac) < MILICIA.limite;
/* botão do jogador: 1 miliciano à mão (custo $ 250, respeita o limite de 24 e o caixa, vai ao posto vago mais importante); devolve null ou o motivo da recusa */
function recrutaMiliciaManual(P, fac) {
  if (!fac.base) return "sem QG";
  if (totalMilicia(P, fac) >= MILICIA.limite) return "a milícia já está no limite de " + MILICIA.limite;
  if (fac.recursos.dinheiro < RECRUTA.milicia.dinheiro) return "falta dinheiro: cada miliciano custa $ " + RECRUTA.milicia.dinheiro;
  const vago = postosDeMilicia(P, fac).find(p => faltaGuarda(P, fac, p) > 0); if (!vago) return "não há posto vago (bases e pontos já têm milícia)";
  recrutaMilicia(P, fac, vago); return null;
}
/* recruta um miliciano do bairro: chega ao QG e anda até o posto vago */
function recrutaMilicia(P, fac, post) {
  const R = RECRUTA.milicia, s = novoRecruta(P, fac, "milicia");
  fac.recursos.dinheiro -= R.dinheiro;
  s.milicia = true; s.bat = null; s.nivel = 1; s.xp = 0; s.x = fac.base.x; s.z = fac.base.z;
  return mandaParaGuarda(P, s, post);
}
/* a cada 5 s por facção: posto perdido devolve a milícia ao QG; sobra do QG vai para posto vago; recruta mais milícia (ritmo e caixa) */
function completaGuardas(P, fac) {
  if (!fac.base) return;
  const postos = postosDeMilicia(P, fac);
  for (const g of fac.guardas || []) {
    if (!g.guardaBase || postos.includes(g.guardaBase)) continue;
    devolveAReserva(P, fac, ativos(g));
    g.guardaBase = null; avisa(P, "guardaperdida", { fac, g });
  }
  fac.guardas = (fac.guardas || []).filter(g => g.guardaBase);
  for (const q of P.esquadroes) if (q.faccao === fac && q.vaiGuarda && !ativos(q).length) q.vaiGuarda = null;
  // sobra nos postos (voltou do posto perdido) vai para o posto vago mais importante
  for (const post of postos) {
    let falta = faltaGuarda(P, fac, post); if (falta <= 0) continue;
    for (const g of fac.guardas) {
      if (falta <= 0) break; const sobra = ativos(g).length - guardaPedida(fac, g.guardaBase); if (sobra <= 0) continue;
      for (const s of ativos(g).slice(-sobra)) { if (falta-- <= 0) break; g.membros = g.membros.filter(m => m !== s); s.sq = null; s.dentro = null; mandaParaGuarda(P, s, post); }
    }
  }
  // recrutamento à parte, regra única: caixa > $ 450 e renda por hora > $ 5 (podeRecrutarMilicia)
  if (P.tempo < (fac.proximaMilicia || 0) || !podeRecrutarMilicia(P, fac)) return;
  const vago = postos.find(p => faltaGuarda(P, fac, p) > 0); if (!vago) return;
  fac.proximaMilicia = P.tempo + MILICIA.cada;
  recrutaMilicia(P, fac, vago);
}
/* decisão da guarda: fica no prédio do posto (a luta é automática; não sai para perseguir).
   Se outro esquadrão amigo já guarnece o prédio, a guarda divide o prédio com ele (não desloca ninguém) e não reemite a ordem a cada ciclo. */
function guardaDaBase(P, sq) {
  if (!ativos(sq).length || sq.combate || !sq.guardaBase) return;
  const base = sq.guardaBase;
  if (sq.estado === "guarnição" && sq.guarda === base) return;
  if (P.tempo - (sq.ultimaOrdemGuarda || -1e9) < GUARDA_BASE.reemite) return;
  sq.ultimaOrdemGuarda = P.tempo; sq.rota = null; sq.alvo = null;
  const [x, z] = centroDoEsquadrao(sq);
  if (Math.hypot(base.x - x, base.z - z) < GUARDA_BASE.ocupaSe) ocupa(P, sq, base); else ordenaPredio(P, sq, base, "defesa");
}
/* esquadrão de assalto que acabou de tomar um ponto espera ali só até a milícia chegar (até MILICIA.esperaMax); devolve true se espera */
function esperaMilicia(P, sq) {
  const e = sq.guarda, fac = sq.faccao;
  if (sq.estado !== "guarnição" || !e || e.dono !== fac || !TIPOS_CHAVE.includes(e.tipo) || soldadosDaGuarda(fac, e) >= guardaPedida(fac, e)) { sq.esperaMil = null; return false; }
  if (!sq.esperaMil || sq.esperaMil.e !== e) sq.esperaMil = { e, desde: P.tempo };
  const vem = aCaminhoDaGuarda(P, fac, e) > 0 || (P.tempo - sq.esperaMil.desde < MILICIA.graca && podeRecrutarMilicia(P, fac));   // só espera se há miliciano a caminho deste ponto ou a facção pode recrutar agora (carência de 30 s)
  return vem && P.tempo - sq.esperaMil.desde < MILICIA.esperaMax;
}
