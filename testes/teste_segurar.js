// Protótipo 19.5: coleira, recarregar sem largar o posto (veículo, troca, dupla) e guarnição (assalto toma, guarnição segura).
// Uso: node testes/teste_segurar.js [semente]
const fs = require('fs');
const src = require('./arquivos.js').map(f => fs.readFileSync(__dirname + '/../src/' + f + '.js', 'utf8')).join('\n');
const G = new Function(src + `return { geraRegiao, criaPartida, criaFaccao, fundaFaccao, escolhaRival, podeComecar, passoDaPartida, HORA, ativos, batalhoesDe, esquadroesDe, ordenaBatalhao,
  recrutaMercenario, declaraGuerra, compra, novoEsquadrao, centroDoEsquadrao, zonaDe, TIPOS_CHAVE, MANDATO, tarefaDoEsquadrao, foraDaColeira, vaiAtacarEsquadrao, pensaMissao, cumpreOrdem,
  novoVeiculo, atribuiVeiculo, posicionaNoLugar, cargaDe, tomaEdificio, ordenaPredio, pontosTomados, entradaDe, avisa, estadoDoEsquadraoTexto: null, MUNICAO_DA, forca, precisaRecarregar, pertoDeBase, importanciaDe, podeTomar, soltaMandato, lugaresDoEsquadrao, completaNaBase, ataqueConjunto, trocaOrdens, MAX_ORDENS, pontoAmeacado, GOV, batalhoesDoGoverno, governoComanda, recrutaMiliciaManual, podeRecrutarMilicia, pedeComando, pedeFuncao, pedeTransferencia, convencePrisioneiro, forcaDaFaccao, soldadosProntos, candidatosACmd, MILICIA, GUARDA_BASE, postosDeMilicia, totalMilicia, pedidoDeMilicia, recrutaMilicia, esperaMilicia, salarioDe, contas, RECRUTA, soldadosDaGuarda, guardaPedida, mandaParaGuarda, passaSoldado, tomadaPermitida, semTomarFora, varredura, pedeAjuda, aCaminhoDaGuarda, soldadosDe, daGuarda, guardaDaBase, IA, tetoDeGuarnicao, voltaAoPosto, CONTRA, contraAtaqueGoverno, esquadraoDaGuarda, completaGuardas, basesDe, aplicaNaBase, juntaReforcos, BATALHAO, recrutaMercenario: recrutaMercenario, moveSoldado, ordenaBatalhao: ordenaBatalhao };`)();
const semente = process.argv[2] || 'B2';
let falhas = 0;
const confere = (nome, ok, detalhe) => { console.log((ok ? '  ok    ' : '  FALHOU ') + nome + (detalhe ? '  [' + detalhe + ']' : '')); if (!ok) falhas++; };
const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);

function novaPartida(sem, recrutas) {
  const reg = G.geraRegiao(sem), P = G.criaPartida(reg); P.dificuldade = 'normal';
  const eu = G.criaFaccao(1, 'Jogador', 0xf2b233, { jogador: true });
  const base = reg.edificios.filter(G.podeComecar).find(e => e.zona.tipo === 'vila') || reg.edificios.filter(G.podeComecar)[0];
  G.fundaFaccao(P, eu, base);
  const tom = [base]; for (let i = 0; i < 3; i++) { const b = G.escolhaRival(reg, P.r, tom); if (!b) break; tom.push(b); G.fundaFaccao(P, G.criaFaccao(2 + i, 'Rival ' + i, 0xff0000), b); }
  const [b] = G.batalhoesDe(P, eu);
  eu.recursos.dinheiro = 50000; for (let i = 0; i < recrutas; i++) G.recrutaMercenario(P, eu);
  G.compra(P, eu, 'cx-bala', 30); b.minimo = { 'cx-bala': 3000 };
  return { reg, P, eu, base, b };
}
const roda = (P, seg, ate) => { const t1 = P.tempo + seg; while (P.tempo < t1) { G.passoDaPartida(P, .25); if (ate && ate()) return true; } return false; };
/* põe o esquadrão num prédio seu a 120 m ou mais da base (para não estar "na base") */
function poeNoPosto(P, eu, base, sq, minimo) {
  const e = base.zona.edificios.filter(o => o !== base && Math.hypot(o.x - base.x, o.z - base.z) > (minimo || 120) && Math.hypot(o.x - base.x, o.z - base.z) < 600).sort((a, c) => Math.hypot(a.x - base.x, a.z - base.z) - Math.hypot(c.x - base.x, c.z - base.z))[0];
  G.tomaEdificio(P, e, eu); sq.x = e.x; sq.z = e.z; sq.guarda = e; sq.estado = 'guarnição'; sq.rota = null; sq.alvo = null; sq.combate = false; G.posicionaNoLugar(P, sq);
  return e;
}
const mandaSoldadosAte = (P, b, n) => { for (let i = 0; i < 40 && G.esquadroesDe(P, b).length < n; i++) roda(P, 20); };

// ------------------------------------------------------------------ coleira
console.log('== Coleira: socorro e perseguição só até 250 m além da área da ordem');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 12);
  G.ordenaBatalhao(P, b, 'proteger', base.zona);
  roda(P, 60);
  const sq = G.esquadroesDe(P, b).find(q => G.tarefaDoEsquadrao(P, q));
  confere('esquadrão do batalhão tem tarefa (coleira vale)', !!sq);
  const rival = P.faccoes.find(f => !f.jogador && !f.governo);   // neutra: não há combate no teste
  // inimigo longe: a mais de 250 m de todo prédio da zona
  const longe = reg.edificios.filter(e => e.zona !== base.zona && base.zona.edificios.every(o => Math.hypot(o.x - e.x, o.z - e.z) > 330))[0];
  const perto = base.zona.edificios.find(e => e !== base);
  const inim = x => G.novoEsquadrao(P, rival, x, ['lider', 'fuzileiro', 'fuzileiro'], { nome: 'Inimigos' });
  const iLonge = inim(longe), iPerto = inim(perto);
  confere('inimigo a mais de 250 m da área: coleira recusa', G.vaiAtacarEsquadrao(P, sq, iLonge, 'socorro') === false && !sq.caca);
  confere('inimigo dentro da área: coleira deixa', G.vaiAtacarEsquadrao(P, sq, iPerto, 'socorro') === true && !!sq.caca);
  // solta a perseguição quando o inimigo passa do limite
  iPerto.guarda = null; const [lx, lz] = G.centroDoEsquadrao(iLonge);
  for (const s of iPerto.membros) { s.x = lx; s.z = lz; } iPerto.x = lx; iPerto.z = lz; iPerto.estado = 'parado';
  sq.estado = 'andando'; sq.proximaMissao = 0; let aviso = null; P.ouvintes.push((t, d) => { if (t === 'mandato' && d.sq === sq) aviso = d; });
  G.pensaMissao(P, sq);
  confere('perseguição solta quando o inimigo passa do limite', !sq.caca && aviso && aviso.motivo === 'voltou', aviso && aviso.porque);
  // inimigo que fugiu: distância não cai
  const iFoge = inim(perto); const [px, pz] = G.centroDoEsquadrao(iFoge);
  G.vaiAtacarEsquadrao(P, sq, iFoge); sq.ignora = null; sq.caca.desde = P.tempo - 60; sq.caca.d0 = 20; aviso = null; sq.estado = 'andando';
  const [sx, sz] = G.centroDoEsquadrao(sq); iFoge.x = px; iFoge.z = pz; sq.x = px - 200; sq.z = pz; for (const s of sq.membros) { s.x = sq.x; s.z = sq.z; }
  sq.combate = false; sq.proximaMissao = 0; sq.avisouMandato = null; G.pensaMissao(P, sq);
  confere('perseguição solta quando o inimigo fugiu', !sq.caca && aviso && aviso.porque === 'fugiu', aviso ? aviso.porque : 'sem aviso; caca ' + !!sq.caca + ' est ' + sq.estado);
  // esquadrão sem ordem de batalhão: segue como antes
  const livre = G.novoEsquadrao(P, eu, base, ['lider', 'fuzileiro', 'fuzileiro', 'fuzileiro'], { nome: 'Livre' });
  confere('esquadrão sem ordem do batalhão não tem coleira', G.vaiAtacarEsquadrao(P, livre, iLonge) === true);
}

// ------------------------------------------------------------------ revezamento
function baixaMunicao(sq, n) { let i = 0; for (const s of G.ativos(sq)) if (s.arma && i++ < n) s.municao = 5; }
const posOf = sq => G.centroDoEsquadrao(sq);
console.log('== Recarregar sem largar o posto: (2) troca com outro esquadrão do mesmo mandato');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 14);
  G.ordenaBatalhao(P, b, 'proteger', base.zona);
  roda(P, 120);
  const sqs = G.esquadroesDe(P, b);
  confere('há 2 esquadrões ou mais', sqs.length >= 2, sqs.length);
  const [A, B] = sqs; poeNoPosto(P, eu, base, A, 120); poeNoPosto(P, eu, base, B, 300); const posto = posOf(A);
  const mais = sqs.filter(q => q !== A && q !== B); for (const q of mais) for (const s of q.membros) s.municao = 0;   // só B está livre
  for (const q of [B]) for (const s of G.ativos(q)) s.municao = G.cargaDe(s);
  baixaMunicao(A, G.ativos(A).length);
  A.proximaMissao = 0; B.proximaMissao = 0; A.tarefa = B.tarefa; A.combate = B.combate = false;
  G.pensaMissao(P, A);
  confere('esquadrão espera no posto (não larga)', !!A.rev && A.rev.tipo === 'troca' && !!B.cobre, A.rev && A.rev.tipo);
  let saiuAntes = false, bChegou = false, aNaBase = false, aVoltou = false, bSoltou = false;
  const dFinal = [];
  for (let t = 0; t < 900; t += 1) {
    roda(P, 1); A.proximaMissao = Math.min(A.proximaMissao, P.tempo); B.proximaMissao = Math.min(B.proximaMissao, P.tempo);
    if (!A.rev && !B.cobre && !bChegou) break;
    const dB = dist(posOf(B), posto) < 80, dA = dist(posOf(A), posto) < 80;
    if (!bChegou && dB) bChegou = true;
    if (!bChegou && !dA) saiuAntes = true;
    if (G.pertoDeBase(P, eu, A)) aNaBase = true;
    if (aNaBase && bChegou && !B.cobre) { bSoltou = true; break; }
  }
  confere('o posto nunca ficou vazio: A só saiu depois de B chegar', !saiuAntes && bChegou);
  confere('A foi à base recarregar', aNaBase);
  confere('depois que A voltou ao posto, B foi solto', bSoltou && dist(posOf(A), posto) < 100, dist(posOf(A), posto).toFixed(0) + ' m');
  confere('A recarregou', G.ativos(A).every(s => !s.arma || s.municao > 20));
}
console.log('== Recarregar sem largar o posto: (3) deixa no posto os 2 soldados com mais munição');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 8);
  G.ordenaBatalhao(P, b, 'proteger', base.zona);
  roda(P, 120);
  const sqs = G.esquadroesDe(P, b); const A = sqs[0];
  for (const q of sqs) if (q !== A) for (const s of q.membros) s.vida = 'morto';   // só A
  roda(P, 5);
  poeNoPosto(P, eu, base, A, 120); A.missao = A.missao || { tipo: 'defender', alvo: base.zona }; const todos = G.ativos(A); const n0 = todos.length;
  confere('esquadrão com 4 ou mais', n0 >= 4, n0);
  todos.forEach((s, i) => { s.municao = i < 2 ? G.cargaDe(s) : 5; });
  const bons = todos.slice(0, 2); const posto = posOf(A);
  A.proximaMissao = 0; G.pensaMissao(P, A);
  const g = A.guardaPosto || { membros: [], proximaMissao: 0 };
  confere('2 soldados ficaram num esquadrão no posto', !!g && G.ativos(g).length === 2 && bons.every(s => s.sq === g), g && G.ativos(g).length);
  confere('o resto vai à base', G.ativos(A).length === n0 - 2 && A.estado === 'andando', A.estado);
  let junto = false;
  for (let t = 0; t < 1200; t++) { roda(P, 1); A.proximaMissao = Math.min(A.proximaMissao, P.tempo); if (g.proximaMissao > P.tempo) g.proximaMissao = P.tempo; if (!A.guardaPosto) { junto = true; break; } }
  confere('depois de recarregar, o esquadrão volta e junta a dupla', junto && G.ativos(A).length === n0, G.ativos(A).length + ' de ' + n0);
  confere('o posto ficou ocupado enquanto isso', dist(posOf(g.membros.length ? g : A), posto) < 100 || junto);
}
console.log('== Recarregar sem largar o posto: (1) veículo de carga leva a munição ao posto');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 8);
  G.ordenaBatalhao(P, b, 'proteger', base.zona);
  roda(P, 120);
  const v = G.novoVeiculo(eu, 2); G.atribuiVeiculo(P, v, b);
  b.municao.bala = 4000; b.municao.cinta = 2000; b.municao.suprimento = 100;
  roda(P, 30);
  const sq = G.esquadroesDe(P, b)[0]; for (const q of G.esquadroesDe(P, b)) if (q !== sq) for (const s of q.membros) s.vida = 'morto';
  roda(P, 5);
  confere('o veículo tem motorista', !!v.motorista, v.estado);
  for (const s of G.ativos(sq)) if (s.arma) s.municao = 5;
  poeNoPosto(P, eu, base, sq, 120); const posto = posOf(sq); sq.proximaMissao = 0; G.pensaMissao(P, sq);
  confere('esquadrão pede a entrega e espera no posto', !!sq.rev && sq.rev.tipo === 'veiculo', sq.rev && sq.rev.tipo);
  let max = 0, entregue = false, chegouBase = false;
  for (let t = 0; t < 600 && !entregue; t++) { roda(P, 1); sq.proximaMissao = Math.min(sq.proximaMissao, P.tempo); max = Math.max(max, dist(posOf(sq), posto)); if (G.pertoDeBase(P, eu, sq)) chegouBase = true; entregue = sq.rev && sq.rev.pedido.entregue; }
  confere('o veículo entregou a munição no posto', entregue, 'veículo ' + v.estado);
  confere('o esquadrão não saiu do posto (máx ' + max.toFixed(0) + ' m)', max < 60 && !chegouBase);
  confere('munição cheia depois da entrega', G.ativos(sq).every(s => !s.arma || s.municao >= G.cargaDe(s) * .99));
}

// ------------------------------------------------------------------ guarnição

// ------------------------------------------------------------------ correções da 2ª rodada
console.log('== 2ª rodada: ordem manual, vagas da dupla, veículo que entregou, ataque conjunto, ordens da IA');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 14);
  G.ordenaBatalhao(P, b, 'proteger', base.zona); roda(P, 120);
  const sqs = G.esquadroesDe(P, b); const [A, B] = sqs; poeNoPosto(P, eu, base, A, 120); poeNoPosto(P, eu, base, B, 300);
  for (const q of sqs.slice(2)) for (const s of q.membros) s.vida = 'morto';
  A.tarefa = B.tarefa; for (const s of G.ativos(B)) s.municao = G.cargaDe(s);
  baixaMunicao(A, G.ativos(A).length); A.proximaMissao = 0; G.pensaMissao(P, A);
  confere('(1) troca em curso', !!A.rev && !!B.cobre);
  A.fixo = true; A.proximaMissao = 0; G.pensaMissao(P, A);
  confere('(1) ordem manual do esquadrão encerra o revezamento (rev e cobre soltos)', !A.rev && !B.cobre && !A.voltaPosto);
  A.fixo = false; poeNoPosto(P, eu, base, A, 120);
  // dupla: ordem manual da dupla a solta
  for (const s of G.ativos(A)) s.municao = G.cargaDe(s); G.ativos(A).forEach((s, i) => { s.municao = i < 2 ? G.cargaDe(s) : 5; });
  for (const s of G.ativos(B)) s.municao = 0;   // B não serve de cobertura: cai para a dupla
  A.proximaMissao = 0; G.pensaMissao(P, A);
  const g = A.guardaPosto; confere('(1) dupla formada', !!g && !!g.guardaDoPosto, G.ativos(A).length + ' soldados, rev ' + (A.rev && A.rev.tipo) + ', estado ' + A.estado + ', combate ' + A.combate);
  confere('(3) lugares livres = 6 menos a dupla', G.lugaresDoEsquadrao(A) === G.ativos(A).length + (6 - G.ativos(A).length - G.ativos(g).length) && G.lugaresDoEsquadrao(A) === 4);
  // reserva esperando na base: completaNaBase não passa de 6 com a dupla
  for (let i = 0; i < 4; i++) { const s = G.recrutaMercenario(P, eu); if (s) { s.bat = b; } }
  A.x = base.x; A.z = base.z; A.estado = 'parado'; A.guarda = null; G.posicionaNoLugar(P, A);
  G.completaNaBase(P, A, base);
  confere('(3) completaNaBase não passa de 6 com a dupla (' + G.ativos(A).length + ' + dupla ' + G.ativos(g).length + ')', G.ativos(A).length + G.ativos(g).length <= 6);
  // (5) ataque conjunto não puxa quem recarrega
  A.rev = { tipo: 'troca', cobertura: B, desde: P.tempo }; const ordA = A.ordem; let conj = false; const ou = (t) => { if (t === 'ataqueconjunto') conj = true; }; P.ouvintes.push(ou);
  G.ataqueConjunto(P, b, [A, B], () => true);
  confere('(5) ataque conjunto não puxa esquadrão com rev', A.ordem === ordA && !conj); A.rev = null;
  g.fixo = true; g.proximaMissao = 0; G.pensaMissao(P, g);
  confere('(1) dupla obedece ordem manual: vira esquadrão comum', !g.guardaDoPosto && !A.guardaPosto);
}
{
  // (4) veículo entregou e ainda falta munição: passa na hora para a dupla
  const { reg, P, eu, base, b } = novaPartida(semente, 8);
  G.ordenaBatalhao(P, b, 'proteger', base.zona); roda(P, 120);
  const sqs = G.esquadroesDe(P, b); const A = sqs[0]; for (const q of sqs) if (q !== A) for (const s of q.membros) s.vida = 'morto';
  roda(P, 5); poeNoPosto(P, eu, base, A, 120);
  G.ativos(A).forEach((s, i) => { s.municao = i < 2 ? G.cargaDe(s) : 5; });
  A.rev = { tipo: 'veiculo', pedido: { entregue: true, falhou: false, cancelado: false }, desde: P.tempo }; A.proximaMissao = 0; G.pensaMissao(P, A);
  confere('(4) veículo entregou e ainda falta: rev encerrado e a dupla ficou no posto na hora', !A.rev && !!A.guardaPosto && A.semVeiculoAte > P.tempo);
}
{
  // (7) ordens da IA retidas por 2 h não são cortadas pelo limite
  const { reg, P, eu, base, b } = novaPartida(semente, 4);
  const zs = reg.zonas.slice(0, 6); b.ordens = zs.slice(0, 4).map((z, i) => ({ tipo: 'proteger', alvo: z, desde: P.tempo, id: 100 + i }));
  const antes = b.ordens.slice(); G.trocaOrdens(P, b, [{ tipo: 'tomar', alvo: zs[5] }]);
  confere('(7) as 4 ordens retidas ficam; a nova espera', b.ordens.length === 4 && antes.every(o => b.ordens.includes(o)));
  P.tempo += G.IA.minimoOrdem + 1; G.trocaOrdens(P, b, [{ tipo: 'tomar', alvo: zs[5] }]);
  confere('(7) passadas 2 h, a nova entra', b.ordens.some(o => o.tipo === 'tomar') && b.ordens.length === 1);
}

console.log('== 4ª rodada: teto de guarnição por personalidade e postura; dupla com esquadrão cheio');
{
  const fr = (f, b, n) => G.tetoDeGuarnicao({ faccao: f, postura: b }, n);
  const rv = p => ({ jogador: false, personalidade: p }), jg = { jogador: true };
  confere('rival agressiva: 1/3 (6 esq = 2)', fr(rv('agressiva'), null, 6) === 2 && fr(rv('agressiva'), null, 5) === 1);
  confere('rival oportunista e comerciante: 1/2 (6 esq = 3)', fr(rv('oportunista'), null, 6) === 3 && fr(rv('comerciante'), null, 6) === 3);
  confere('rival defensiva: 2/3 (6 esq = 4, 5 esq = 3)', fr(rv('defensiva'), null, 6) === 4 && fr(rv('defensiva'), null, 5) === 3);
  confere('jogador: agressivo 1/3, equilibrado 1/2, cauteloso 2/3 (6 esq)', fr(jg, 'agressivo', 6) === 2 && fr(jg, 'equilibrado', 6) === 3 && fr(jg, 'cauteloso', 6) === 4);
  confere('mínimo 1 com 2 ou mais esquadrões (menos agressivo: 2 esq = 0, assaltam os dois); 0 com 1 (regra do sozinho)', fr(rv('agressiva'), null, 2) === 0 && fr(jg, 'agressivo', 3) === 1 && fr(rv('oportunista'), null, 2) === 1 && fr(rv('defensiva'), null, 2) === 1 && fr(jg, 'cauteloso', 1) === 0);
  // na prática: postura do batalhão muda quantos seguram (6 esquadrões ficticios não cabem; confere com a função usada pelo líder)
  const { reg, P, eu, base, b } = novaPartida(semente, 14);
  G.ordenaBatalhao(P, b, 'proteger', base.zona); roda(P, 120);
  const sqs = G.esquadroesDe(P, b); const A = sqs[0]; for (const q of sqs) if (q !== A) for (const s of q.membros) s.vida = 'morto';
  roda(P, 5); poeNoPosto(P, eu, base, A, 120);
  G.ativos(A).forEach((s, i) => { s.municao = i < 2 ? G.cargaDe(s) : 5; });
  A.proximaMissao = 0; G.pensaMissao(P, A); const g = A.guardaPosto;
  confere('dupla formada para o teste de esquadrão cheio', !!g && G.ativos(g).length === 2);
  // enche A de volta até 6 com soldados de fora, depois tenta juntar a dupla
  for (let i = 0; i < 6 && G.ativos(A).length < 6; i++) { const s = G.recrutaMercenario(P, eu); if (s && s.vida !== 'morto') { s.bat = b; G.moveSoldado(P, s, A); } }
  const nA = G.ativos(A).length, nG = G.ativos(g).length;
  A.voltaPosto = { x: G.centroDoEsquadrao(g)[0], z: G.centroDoEsquadrao(g)[1], e: null, guarda: g, ate: P.tempo + 999 }; A.x = A.voltaPosto.x; A.z = A.voltaPosto.z; A.estado = 'parado'; A.guarda = null; A.combate = false; g.combate = false;
  G.voltaAoPosto(P, A);
  confere('juntar a dupla com esquadrão cheio: não passa de 6 (' + G.ativos(A).length + ')', G.ativos(A).length <= 6 && G.ativos(A).length + G.ativos(g).length === nA + nG);
  confere('quem não coube fica como esquadrão comum (dupla solta)', !g.guardaDoPosto && !A.guardaPosto);
  // ordem recusada não encerra o revezamento
  A.rev = { tipo: 'troca', cobertura: A, desde: P.tempo }; const r = G.ordenaBatalhao(P, b, 'avancar', P.faccoes.find(f => !f.jogador && !f.governo));
  confere('ordem recusada ("avançar" sem guerra") não mexe no revezamento', !!r && !!A.rev); A.rev = null;
}

console.log('== 5ª rodada: começo mais calmo do governo, guarda fixa das bases, limite de 6 por esquadrão');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 6);
  const gov = P.governo;
  G.CONTRA.raio = 1e6; G.CONTRA.minimoGuarnicao = 1;
  const chaves = reg.edificios.filter(e => e.doGovernoNoInicio && G.TIPOS_CHAVE.includes(e.tipo) && e.dono === gov).slice(0, 8);
  for (const e of chaves) G.tomaEdificio(P, e, eu);
  const contra = () => P.esquadroes.filter(q => q.faccao === gov && q.contra && G.ativos(q).length).length;
  for (const q of P.esquadroes) if (q.faccao === gov) { q.combate = false; if (q.estado === 'andando') q.estado = 'parado'; }
  P.tempo = 5 * G.HORA; G.contraAtaqueGoverno(P);
  confere('antes de 6 h o governo não sai para retomar', contra() === 0, contra());
  P.tempo = 10 * G.HORA; G.contraAtaqueGoverno(P); G.contraAtaqueGoverno(P); G.contraAtaqueGoverno(P);
  confere('de 6 h a 24 h: 1 contra-ataque por vez', contra() === 1, contra());
  for (const q of P.esquadroes) if (q.faccao === gov) { q.contra = false; q.estado = 'parado'; }
  P.tempo = 30 * G.HORA; G.contraAtaqueGoverno(P); G.contraAtaqueGoverno(P); G.contraAtaqueGoverno(P);
  confere('depois de 24 h: até 2 por vez, como antes', contra() === 2, contra());
}
{
  // limite de 6 por esquadrão: transferência de longe, completaNaBase e juntaReforcos
  const { reg, P, eu, base, b } = novaPartida(semente, 8);
  const X = G.esquadroesDe(P, b)[0]; poeNoPosto(P, eu, base, X, 0); X.x = base.x; X.z = base.z; X.guarda = base; G.posicionaNoLugar(P, X);
  while (G.ativos(X).length < 6) { const s = G.recrutaMercenario(P, eu); G.moveSoldado(P, s, X); }
  const rs = G.recrutaMercenario(P, eu); if (rs.sq) { rs.sq.membros = rs.sq.membros.filter(m => m !== rs); rs.sq = null; }
  rs.vida = 'reserva'; rs.esperaEm = base; rs.bat = b; eu.reserva.push(rs); rs.pedido = { tipo: 'transferir', destino: X };
  G.aplicaNaBase(P, X, base);
  confere('transferência: esquadrão cheio não recebe o 7º (continua esperando)', G.ativos(X).length === 6 && rs.vida === 'reserva');
  rs.pedido = null; G.completaNaBase(P, X, base);
  confere('completaNaBase não passa de 6', G.ativos(X).length <= 6);
  const Y = G.novoEsquadrao(P, eu, base, ['lider', 'fuzileiro'], { nome: 'Y' }); Y.bat = X.bat; const Z = G.novoEsquadrao(P, eu, base, ['lider', 'fuzileiro', 'fuzileiro', 'fuzileiro', 'fuzileiro'], { nome: 'Z' }); Z.estado = 'parado'; Y.estado = 'parado'; Y.x = Z.x = base.x; Y.z = Z.z = base.z;
  G.juntaReforcos(P, Y);
  confere('juntaReforcos não passa de 6 (5 + 2 não junta)', G.ativos(Z).length === 5 && G.ativos(Y).length === 2, 'Z ' + G.ativos(Z).length + ' Y ' + G.ativos(Y).length + ' semArma Z ' + Z.membros.filter(m => !m.arma).length);
}


console.log('== 7ª rodada: quem tem ordem de proteger não toma prédio fora da zona; o temporário a caminho da guarda não toma prédio');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 6);
  G.ordenaBatalhao(P, b, 'proteger', base.zona); roda(P, 120);
  const sq = G.esquadroesDe(P, b)[0]; poeNoPosto(P, eu, base, sq, 120);
  const candidatos = reg.edificios.filter(e => !e.dono && e.zona !== base.zona && !G.TIPOS_CHAVE.includes(e.tipo) && G.podeTomar(P, eu, e));
  const passa = (q, e) => { q.estado = 'andando'; q.guarda = null; q.combate = false; q.x = e.x + 3; q.z = e.z; q.rota = [[e.x + 3, e.z], [e.x + 3, e.z + 50]]; q.passo = 1; q.alvo = null; q.sub = null; q.ordem = { tipo: 'avancar', alvo: base, destino: [base.x, base.z], visitados: new Set() }; for (const s of q.membros) { s.x = q.x; s.z = q.z; } G.varredura(P); };
  const e1 = candidatos[0], e2 = candidatos[1], e3 = candidatos[2];
  // controle: esquadrão sem ordem de batalhão (livre) toma o prédio por onde passa
  const livre = G.novoEsquadrao(P, eu, null, ['lider', 'fuzileiro'], { nome: 'Livre', x: e1.x, z: e1.z }); passa(livre, e1);
  confere('controle: esquadrão livre toma o prédio por onde passa', e1.dono === eu);
  confere('esquadrão com ordem de proteger, indo retomar um posto, tem a restrição', G.semTomarFora(P, sq));
  passa(sq, e2);
  confere('esquadrão com ordem de proteger não toma o prédio fora da zona no caminho', e2.dono !== eu);
  const t = G.novoEsquadrao(P, eu, null, ['lider', 'fuzileiro'], { nome: 'Temp', x: e3.x, z: e3.z }); t.vaiGuarda = base; passa(t, e3);
  confere('o temporário a caminho da guarda não toma prédio no caminho', e3.dono !== eu);
}


console.log('== 9ª rodada: milícia (recrutada à parte, $ 2,50/h, só fuzil I, 2 por ponto), assalto segue avançando');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 4);
  const reserva0 = eu.reserva.length, sold0 = G.soldadosDe(P, b).length;
  eu.recursos.dinheiro = 50000; eu.rendaHora = 100;
  roda(P, 200);
  const ms = P.soldados.filter(s => s.faccao === eu && s.milicia);
  confere('a milícia é recrutada sozinha, à parte (não mexe na reserva nem nos soldados do batalhão)', ms.length > 0 && eu.reserva.length === reserva0 && G.soldadosDe(P, b).length === sold0, ms.length + ' milicianos');
  confere('só fuzil nível I e sem batalhão', ms.every(s => s.arma === 'fuzil' && (s.nivel || 1) === 1 && !s.bat));
  confere('salário de $ 2,50/h', ms.every(s => G.salarioDe(s) === 2.5));
  const m = ms[0]; const fuzileiroComum = P.soldados.find(s => s.faccao === eu && !s.milicia && s.vida === 'ok'); 
  confere('atributos mais fracos que os de um mercenário (faixa 15 a 40)', ms.every(s => s.atr.coragem <= 40 && s.atr.coragem >= 15));
  confere('milícia não pode comandar batalhão', !G.candidatosACmd(P, eu).some(s => s.milicia));
  roda(P, 600, () => { eu.rendaHora = 100; eu.recursos.dinheiro = Math.max(eu.recursos.dinheiro, 5000); return false; });
  const qg = G.esquadraoDaGuarda(eu, base);
  confere('QG com 4 milicianos', !!qg && G.ativos(qg).length === 4, qg && G.ativos(qg).length);
  confere('a milícia fica no prédio (esquadrão parado, sem batalhão nem missão)', qg.estado === 'guarnição' && qg.guarda === base && !qg.bat && !qg.missao);
  // 2 por ponto tomado
  const zn = base.zona; const ponto = zn.chaves.filter(e => e !== base).sort((a, c) => Math.hypot(a.x - base.x, a.z - base.z) - Math.hypot(c.x - base.x, c.z - base.z))[0];
  G.tomaEdificio(P, ponto, eu);
  confere('ponto tomado entra nos postos da milícia (pede 2)', G.postosDeMilicia(P, eu).includes(ponto) && G.guardaPedida(eu, ponto) === 2);
  roda(P, 1200, () => { eu.rendaHora = 100; eu.recursos.dinheiro = Math.max(eu.recursos.dinheiro, 5000); return G.soldadosDaGuarda(eu, ponto) === 2; });
  confere('2 milicianos no ponto tomado (andaram até lá)', G.soldadosDaGuarda(eu, ponto) === 2, G.soldadosDaGuarda(eu, ponto));
  confere('o total da milícia bate com o pedido (n de m)', G.totalMilicia(P, eu) <= G.pedidoDeMilicia(P, eu) + 4, G.totalMilicia(P, eu) + ' de ' + G.pedidoDeMilicia(P, eu));
  // ponto perdido devolve a milícia (vai ao QG e depois a outro posto vago)
  const rival = P.faccoes.find(f => !f.jogador && !f.governo); const sol = G.ativos(G.esquadraoDaGuarda(eu, ponto)).slice();
  G.tomaEdificio(P, ponto, rival); G.completaGuardas(P, eu);
  confere('ponto perdido: a milícia sobrevivente sai do posto e volta ao QG', sol.every(s => !s.sq || s.sq.livreVolta || s.sq === G.esquadraoDaGuarda(eu, base)) && !G.esquadraoDaGuarda(eu, ponto));
  // sem dinheiro a milícia não cresce
  eu.recursos.dinheiro = -100; const n1 = G.totalMilicia(P, eu); G.tomaEdificio(P, zn.chaves.filter(e => e !== base && e !== ponto)[0], eu); eu.proximaMilicia = 0; roda(P, 120);
  confere('caixa negativo: a milícia não cresce', G.totalMilicia(P, eu) <= n1, n1 + ' -> ' + G.totalMilicia(P, eu));
}
{
  // assalto segue avançando; só espera a milícia; esquadrão sozinho avança
  const { reg, P, eu, base, b } = novaPartida(semente, 8);
  const zn = reg.zonas.filter(z => z !== base.zona && z.chaves.length >= 3 && z.dono !== eu)[0];
  G.ordenaBatalhao(P, b, 'tomar', zn); roda(P, 60);
  const sqs = G.esquadroesDe(P, b); const sq = sqs[0];
  const ponto = zn.chaves[0]; G.tomaEdificio(P, ponto, eu); sq.x = ponto.x; sq.z = ponto.z; sq.guarda = ponto; sq.estado = 'guarnição'; sq.combate = false; sq.rota = null; G.posicionaNoLugar(P, sq);
  b.proximo = 0; roda(P, 6);
  confere('nenhum esquadrão de assalto vira "guarnição" (papel de assalto em todos)', G.esquadroesDe(P, b).every(q => q.papel === 'assalta' && !(q.missao && q.missao.tipo === 'guarnicao')));
  const poe = () => { G.tomaEdificio(P, ponto, eu); sq.x = ponto.x; sq.z = ponto.z; sq.guarda = ponto; sq.estado = 'guarnição'; sq.combate = false; };
  eu.recursos.dinheiro = 5000; eu.rendaHora = 100; for (const q of P.esquadroes) if (q.vaiGuarda) q.vaiGuarda = null;
  poe(); sq.esperaMil = null; const espera0 = G.esperaMilicia(P, sq);
  confere('logo depois de tomar o ponto, espera um pouco a milícia (carência)', espera0 === true);
  for (const q of P.esquadroes) if (q.vaiGuarda) q.vaiGuarda = null; eu.recursos.dinheiro = -500;   // a milícia não vem
  poe(); sq.esperaMil = null; confere('sem miliciano a caminho e sem poder recrutar: não espera nem a carência', G.esperaMilicia(P, sq) === false);
  P.tempo += G.MILICIA.graca + 5; poe(); const espera1 = G.esperaMilicia(P, sq);
  confere('se a milícia não vem, deixa de esperar e segue avançando', espera1 === false);
  // com a milícia no ponto não espera
  poe(); sq.esperaMil = null; sq.esperaMil = { e: ponto, desde: P.tempo - G.MILICIA.graca - 5 }; const mil = G.recrutaMilicia(P, eu, ponto); eu.recursos.dinheiro = 50000;
  const algum = P.soldados.find(s => s.faccao === eu && s.milicia); 
  confere('milícia a caminho do ponto: espera até chegar', G.esperaMilicia(P, sq) === true);
  // esquadrão sozinho avança (sem reforço para esperar)
  for (const q of G.esquadroesDe(P, b)) if (q !== sq) for (const s of q.membros) s.vida = 'morto';
  b.proximo = 0; roda(P, 6);
  const so = G.esquadroesDe(P, b); confere('esquadrão sozinho: papel de assalto, não espera reforço', so.length === 1 && so[0].papel === 'assalta');
}

console.log('== 10ª rodada: regra única de recrutar sozinha, botão do jogador, prisioneiro e comando');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 4);
  eu.recursos.dinheiro = 5000; eu.rendaHora = undefined;
  confere('primeira hora (renda indefinida): ninguém recruta sozinho', G.podeRecrutarMilicia(P, eu) === false);
  eu.rendaHora = 5; confere('renda exatamente $ 5/h não basta (precisa ser maior)', G.podeRecrutarMilicia(P, eu) === false);
  eu.rendaHora = 6; eu.recursos.dinheiro = 450; confere('caixa exatamente $ 450 não basta', G.podeRecrutarMilicia(P, eu) === false);
  eu.recursos.dinheiro = 451; confere('caixa > $ 450 e renda > $ 5: recruta sozinho', G.podeRecrutarMilicia(P, eu) === true);
  eu.rendaHora = 0; eu.recursos.dinheiro = 5000; const antes = G.totalMilicia(P, eu); eu.proximaMilicia = 0; G.completaGuardas(P, eu);
  confere('jogador sem renda > $ 5/h não recruta sozinho', G.totalMilicia(P, eu) === antes);
  const caixa0 = eu.recursos.dinheiro; const r = G.recrutaMiliciaManual(P, eu);
  confere('mas recruta 1 à mão ($ 250)', r === null && G.totalMilicia(P, eu) === antes + 1 && eu.recursos.dinheiro === caixa0 - 250, String(r));
  eu.recursos.dinheiro = 100; confere('botão recusa sem dinheiro', typeof G.recrutaMiliciaManual(P, eu) === 'string');
  // limite exato de 24 (contado uma vez)
  eu.recursos.dinheiro = 1e6; eu.rendaHora = 100;
  for (let i = 0; i < 40; i++) { for (let k = 0; k < 40; k++) { const z = reg.zonas[k % reg.zonas.length]; for (const e of z.chaves) if (!e.dono) G.tomaEdificio(P, e, eu); } eu.proximaMilicia = 0; G.completaGuardas(P, eu); }
  confere('limite de 24 contado uma vez só (total ' + G.totalMilicia(P, eu) + ')', G.totalMilicia(P, eu) === G.MILICIA.limite);
  confere('no limite, nem sozinho nem à mão', G.podeRecrutarMilicia(P, eu) === false && typeof G.recrutaMiliciaManual(P, eu) === 'string');
  // miliciano não comanda, não troca função nem transfere; força não conta milícia
  const m = P.soldados.find(s => s.faccao === eu && s.milicia); m.xp = 9999; m.atr.lideranca = 100;
  confere('miliciano não pode comandar batalhão', typeof G.pedeComando(P, m) === 'string');
  confere('miliciano não troca de função nem de esquadrão', G.pedeFuncao(P, m, 'metralhador') === false && G.pedeTransferencia(P, m, 'novo') === false);
  confere('miliciano não entra na força nem nos soldados prontos', G.soldadosProntos(P, eu) === P.soldados.filter(s => s.faccao === eu && s.vida === 'ok' && s.arma && !s.milicia).length);
  // prisioneiro convertido deixa de ser miliciano
  const rival = P.faccoes.find(f => !f.jogador && !f.governo); const p = m; p.faccao = rival; p.vida = 'rendido'; rival.prisioneiros = rival.prisioneiros || []; eu.prisioneiros = eu.prisioneiros || []; eu.prisioneiros.push(p);
  eu.recursos.influencia = 1000; p.atr.disciplina = 0; p.recusou = -20; let tentou = false; for (let i = 0; i < 20 && p.milicia; i++) { G.convencePrisioneiro(P, eu, p); }
  confere('prisioneiro (ex-miliciano) convertido deixa de ser miliciano e de ter salário de milícia', !p.milicia && !p.salario);
}

console.log('== 11ª/12ª rodada: a reação rápida do governo só sai quando atacado (combate com o governo, do batalhão, perto)');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 4);
  const gov = P.governo; G.batalhoesDoGoverno(P);
  const bs = P.govBats.filter(x => x.pontos.length >= 1), B1 = bs[0], B2 = bs[1];
  const pt = B1.pontos[0], pontos = B1.pontos.filter(e => e.dono === gov);
  const q = G.novoEsquadrao(P, eu, null, ['lider', 'fuzileiro', 'fuzileiro'], { nome: 'Passando', x: pt.x + 100, z: pt.z });
  q.estado = 'andando'; q.combate = false; q.alvo = null; q.sub = null; q.ordem = { tipo: 'avancar', destino: [pt.x + 400, pt.z], visitados: new Set() };
  const amea = (qq, x, z, comb) => G.pontoAmeacado(P, gov, B1, pontos, qq, x, z, comb || []);
  confere('esquadrão que só passa a 100 m do ponto do governo não dispara a reação', amea(q, pt.x + 100, pt.z) === null);
  q.ordem.alvo = pt; confere('ordem de ataque ao ponto mas ainda longe (400 m): não dispara', amea(q, pt.x + 400, pt.z) === null);
  confere('ordem de ataque ao ponto e já perto (< 150 m): dispara', amea(q, pt.x + 100, pt.z) === pt);
  q.ordem.alvo = null; q.combate = true;
  confere('combate entre outras facções perto do ponto (sem soldado do governo): não dispara', amea(q, pt.x + 100, pt.z, []) === null);
  const combGov = [{ b: B1, x: pt.x + 120, z: pt.z }]; q.combateCom = new Set([gov]);
  confere('combate com esquadrão do governo do batalhão perto e ponto a menos de 150 m: dispara', pontos.includes(amea(q, pt.x + 100, pt.z, combGov)));
  const lx = pt.x + 3000, lz = pt.z; confere('o mesmo combate longe de qualquer ponto (a mais de 150 m): não dispara', amea(q, lx, lz, [{ b: B1, x: lx, z: lz }]) === null);
  if (B2) confere('combate de um batalhão não dispara reação de outro', G.pontoAmeacado(P, gov, B2, B2.pontos.filter(e => e.dono === gov), q, pt.x + 100, pt.z, combGov) === null);
  q.combate = false; q.guarda = pt; confere('inimigo dentro do prédio do governo: dispara', amea(q, pt.x, pt.z) === pt);
  confere('combate só conta se o inimigo luta contra o governo (combateCom)', (() => { q.combate = true; q.combateCom = new Set([eu]); q.guarda = null; const r1 = amea(q, pt.x + 100, pt.z, combGov); q.combateCom = new Set([gov]); const r2 = amea(q, pt.x + 100, pt.z, combGov); return r1 === null && pontos.includes(r2); })());
  q.combate = false;
}
{
  // posto caiu / realocação / limite de distância / sem empilhar / outro batalhão volta ao seu posto
  const mk = () => { const { reg, P, eu } = novaPartida(semente, 4); const gov = P.governo; G.batalhoesDoGoverno(P); for (const q of P.esquadroes) if (q.faccao === gov) q.guarda = null; return { reg, P, eu, gov }; };
  const livres = (P, gov) => P.reg.edificios.filter(e => e.dono === gov && G.TIPOS_CHAVE.includes(e.tipo) && !['cidadela', 'governo'].includes(e.tipo) && P.govBats.some(o => o.pontos.includes(e)));
  const par = (P, gov) => { const l = livres(P, gov); for (const a of l) { const c = l.filter(x => x !== a && Math.hypot(x.x - a.x, x.z - a.z) < 500); if (c.length) return [a, c[0]]; } return null; };
  const novoSq = (P, gov, e, posto, B) => { const s = G.novoEsquadrao(P, gov, null, ['lider', 'fuzileiro', 'fuzileiro', 'fuzileiro'], { nome: 'Reagiu', x: e.x, z: e.z }); s.guarda = null; s.estado = 'parado'; s.combate = false; s.posto = posto; s.contra = false; return s; };
  const roda1 = P => { P.proximoGov = 0; G.governoComanda(P); };
  { const { reg, P, eu, gov } = mk(), pr = par(P, gov);
    if (!pr) confere('(sem par de pontos do governo a menos de 500 m nesta semente; ignorado)', true);
    else { const [p1, p2] = pr, B = P.govBats.find(o => o.pontos.includes(p1)); const s = novoSq(P, gov, p1, p1, B); p1.dono = eu; roda1(P);
      confere('posto caiu: o esquadrão vai guarnecer outro ponto do governo livre a até 600 m', s.posto === null && s.estado === 'andando' && s.ordem.alvo && s.ordem.alvo.dono === gov && Math.hypot(s.ordem.alvo.x - p1.x, s.ordem.alvo.z - p1.z) <= G.GOV.realocaRaio, s.ordem.alvo && s.ordem.alvo.tipo); } }
  { const { reg, P, eu, gov } = mk(), pr = par(P, gov);
    if (pr) { const [p1, p2] = pr, B = P.govBats.find(o => o.pontos.includes(p1)); const ocupante = novoSq(P, gov, p2, null, B); ocupante.guarda = p2; ocupante.estado = 'guarnição';
      for (const e of livres(P, gov)) if (e !== p1 && e !== p2) { const o = novoSq(P, gov, e, null, B); o.guarda = e; o.estado = 'guarnição'; }   // todos os outros pontos cheios
      const s = novoSq(P, gov, p1, p1, B); p1.dono = eu; roda1(P);
      confere('realocação para ponto cheio: não empilha (sem ponto livre, o esquadrão é dispensado)', G.ativos(s).length === 0 && s.posto === null, G.ativos(s).length); } }
  { const { reg, P, eu, gov } = mk(), pr = par(P, gov);
    if (pr) { const [p1] = pr, B = P.govBats.find(o => o.pontos.includes(p1)); const s = novoSq(P, gov, p1, p1, B); s.x = p1.x + 9000; s.z = p1.z; p1.dono = eu; roda1(P);
      confere('realocação distante (> 600 m de qualquer ponto): o esquadrão é dispensado', G.ativos(s).length === 0); } }
  { const { reg, P, eu, gov } = mk(), pr = par(P, gov);
    if (pr) { const [p1] = pr, B = P.govBats.find(o => o.pontos.includes(p1)); const s = novoSq(P, gov, p1, 'ronda', B); B.ronda = { sq: s, i: 0, espera: 0 }; for (const e of B.pontos) e.dono = eu; roda1(P);
      confere('ronda realocada: o batalhão antigo fica sem ronda', B.ronda === null); } }
  { const { reg, P, eu, gov } = mk(); const bs = P.govBats.filter(o => o.pontos.some(e => e.dono === gov));
    if (bs.length >= 2) { const [B1, B2] = bs, e2 = B2.pontos.find(e => e.dono === gov); const s2 = novoSq(P, gov, e2, e2, B2); s2.x = e2.x + 200; s2.z = e2.z; roda1(P);
      confere('esquadrão de outro batalhão volta ao seu posto (só o seu batalhão mexe nele)', s2.posto === null && s2.ordem && s2.ordem.alvo === e2); } }
}
console.log(falhas ? '\n' + falhas + ' FALHA(S)' : '\nTudo certo');
process.exit(falhas ? 1 : 0);
