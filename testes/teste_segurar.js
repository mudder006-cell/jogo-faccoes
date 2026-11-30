// Protótipo 19.5: coleira, recarregar sem largar o posto (veículo, troca, dupla) e guarnição (assalto toma, guarnição segura).
// Uso: node testes/teste_segurar.js [semente]
const fs = require('fs');
const src = require('./arquivos.js').map(f => fs.readFileSync(__dirname + '/../src/' + f + '.js', 'utf8')).join('\n');
const G = new Function(src + `return { geraRegiao, criaPartida, criaFaccao, fundaFaccao, escolhaRival, podeComecar, passoDaPartida, HORA, ativos, batalhoesDe, esquadroesDe, ordenaBatalhao,
  recrutaMercenario, declaraGuerra, compra, novoEsquadrao, centroDoEsquadrao, zonaDe, TIPOS_CHAVE, MANDATO, tarefaDoEsquadrao, foraDaColeira, vaiAtacarEsquadrao, pensaMissao, cumpreOrdem,
  novoVeiculo, atribuiVeiculo, posicionaNoLugar, cargaDe, tomaEdificio, ordenaPredio, pontosTomados, entradaDe, avisa, estadoDoEsquadraoTexto: null, MUNICAO_DA, forca, precisaRecarregar, pertoDeBase, importanciaDe, podeTomar, soltaMandato, lugaresDoEsquadrao, completaNaBase, ataqueConjunto, trocaOrdens, MAX_ORDENS, mandaParaGuarda, passaSoldado, tomadaPermitida, semTomarFora, varredura, pedeAjuda, aCaminhoDaGuarda, soldadosDe, daGuarda, guardaDaBase, IA, tetoDeGuarnicao, voltaAoPosto, CONTRA, contraAtaqueGoverno, esquadraoDaGuarda, completaGuardas, basesDe, aplicaNaBase, juntaReforcos, BATALHAO, recrutaMercenario: recrutaMercenario, moveSoldado, ordenaBatalhao: ordenaBatalhao };`)();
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
  eu.recursos.dinheiro = 50000; for (let i = 0; i < recrutas + 4; i++) G.recrutaMercenario(P, eu);   // +4: a guarda do QG leva os 4 primeiros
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
console.log('== Assalto toma, guarnição segura (ordem "tomar")');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 14);
  const zn = reg.zonas.filter(z => z !== base.zona && z.chaves.length >= 4 && z.dono !== eu).sort((a, c) => Math.hypot(a.x - base.x, a.z - base.z) - Math.hypot(c.x - base.x, c.z - base.z))[0];
  G.ordenaBatalhao(P, b, 'tomar', zn);
  roda(P, 60);
  const sqs = G.esquadroesDe(P, b); confere('3 esquadrões ou mais', sqs.length >= 3, sqs.length);
  const o = b.ordens[0];
  const tomaN = n => { for (const e of zn.chaves.slice(0, n)) G.tomaEdificio(P, e, eu); };
  const rodaLider = () => { b.proximo = 0; roda(P, 6); };
  tomaN(1); rodaLider();
  confere('1 ponto tomado: 1 esquadrão já segura (guarnição desde o 1º ponto)', G.esquadroesDe(P, b).filter(q => q.papel === 'segura' && q.missao.tipo === 'guarnicao').length === 1);
  tomaN(2); rodaLider();
  let seg = G.esquadroesDe(P, b).filter(q => q.papel === 'segura');
  confere('2 pontos tomados com 3 esquadrões: no máximo metade segura (1)', seg.length === 1, seg.length);
  confere('quem segura tem missão de guarnição num ponto tomado', seg.length && seg[0].missao.tipo === 'guarnicao' && seg[0].missao.alvo.dono === eu);
  // zona toda tomada: cada esquadrão num ponto importante, a ordem continua "tomar"
  tomaN(zn.chaves.length); rodaLider(); rodaLider();
  const todos = G.esquadroesDe(P, b).filter(q => !q.guardaDoPosto);
  confere('zona tomada: a ordem continua "tomar" (não vira proteger)', o.tipo === 'tomar' && b.ordens.includes(o), o.tipo);
  confere('zona tomada: todos os esquadrões seguram um ponto importante', todos.every(q => q.papel === 'segura' && q.missao && q.missao.tipo === 'guarnicao'), todos.map(q => q.papel).join(','));
  const alvos = new Set(todos.map(q => q.missao.alvo)); confere('pontos diferentes (há ' + zn.chaves.length + ' pontos)', alvos.size === Math.min(todos.length, zn.chaves.length), alvos.size);
  let ok = false; roda(P, 400, () => todos.every(q => q.estado === 'guarnição' && q.guarda === q.missao.alvo || q.combate) && (ok = true));
  confere('cada um chegou e ficou em guarnição no seu ponto', ok);
}
console.log('== Papéis por pontos e esquadrão sozinho');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 14);
  const zn = reg.zonas.filter(z => z !== base.zona && z.chaves.length >= 4 && z.dono !== eu).sort((a, c) => Math.hypot(a.x - base.x, a.z - base.z) - Math.hypot(c.x - base.x, c.z - base.z))[0];
  G.ordenaBatalhao(P, b, 'tomar', zn); roda(P, 60);
  const sqs = G.esquadroesDe(P, b);
  // dá AR e engenheiro ao 1º e AT/granadeiro ao 2º; o 3º é o mais ferido
  const [a, c, d] = sqs; const f = (q, fn) => { const s = G.ativos(q).find(x => x !== q.lider && x.funcao === 'fuzileiro'); if (s) s.funcao = fn; };
  f(a, 'metralhador'); f(a, 'engenheiro'); f(c, 'antitanque'); f(c, 'granadeiro');
  for (const e of zn.chaves.slice(0, 2)) G.tomaEdificio(P, e, eu);
  b.proximo = 0; roda(P, 6);
  const seg = G.esquadroesDe(P, b).filter(q => q.papel === 'segura');
  confere('segura quem tem AR e engenheiro', seg.length === 1 && seg[0] === a, seg.map(q => q.nome).join());
  confere('quem tem AT e granadeiro assalta', c.papel === 'assalta');
  // um esquadrão só: segura o ponto mais importante e espera reforço
  const { reg: reg2, P: P2, eu: eu2, base: base2, b: b2 } = novaPartida(semente, 5);
  const zn2 = reg2.zonas.filter(z => z !== base2.zona && z.chaves.filter(e => G.podeTomar(P2, eu2, e)).length >= 4 && z.dono !== eu2).sort((x, y) => Math.hypot(x.x - base2.x, x.z - base2.z) - Math.hypot(y.x - base2.x, y.z - base2.z))[0];
  G.ordenaBatalhao(P2, b2, 'tomar', zn2); roda(P2, 30);
  const solo = G.esquadroesDe(P2, b2); for (const q of solo.slice(1)) for (const s of q.membros) s.vida = 'morto';
  const ordem = b2.ordens[0]; const pts = zn2.chaves.slice(0, 2); for (const e of pts) G.tomaEdificio(P2, e, eu2);
  b2.proximo = 0; roda(P2, 6);
  const so = G.esquadroesDe(P2, b2); const melhor = pts.slice().sort((x, y) => G.importanciaDe(y) - G.importanciaDe(x))[0];
  confere('sozinho: segura o ponto mais importante', so.length === 1 && so[0].papel === 'segura' && so[0].missao.alvo === melhor, so.length + ' esq');
  const matasExtras = () => { for (const q of G.esquadroesDe(P2, b2)) if (q !== so[0]) for (const s of q.membros) s.vida = 'morto'; };
  matasExtras(); P2.tempo += 60; for (const e of pts) G.tomaEdificio(P2, e, eu2); b2.proximo = 0; roda(P2, 6);
  confere('sozinho: com 1 min de espera (menos de 2 h) ainda segura', so[0].papel === 'segura' && !ordem.semReforco, so[0].papel);
  matasExtras(); for (const e of pts) G.tomaEdificio(P2, e, eu2); ordem.esperaDesde = P2.tempo - G.MANDATO.esperaReforco - 1; b2.proximo = 0; roda(P2, 1);   // espera começou há mais de 2 h
  confere('sozinho: passadas 2 h sem reforço, volta a assaltar', ordem.semReforco === true && so[0].papel === 'assalta', so[0].papel + ' / semReforco ' + ordem.semReforco);
}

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
  const reg = G.geraRegiao(semente), P = G.criaPartida(reg); P.dificuldade = 'normal';
  const eu = G.criaFaccao(1, 'Jogador', 0xf2b233, { jogador: true });
  const base = reg.edificios.filter(G.podeComecar).find(e => e.zona.tipo === 'vila') || reg.edificios.filter(G.podeComecar)[0];
  G.fundaFaccao(P, eu, base); eu.recursos.dinheiro = 50000;
  const [b] = G.batalhoesDe(P, eu);
  const sqInicial = G.esquadroesDe(P, b)[0], n0 = G.ativos(sqInicial).length;
  const r = []; for (let i = 0; i < 5; i++) r.push(G.recrutaMercenario(P, eu));
  const gq = G.esquadraoDaGuarda(eu, base);
  confere('recruta novo vai primeiro para a guarda do QG (4)', !!gq && G.ativos(gq).length === 4 && r.slice(0, 4).every(s => s.sq === gq), gq && G.ativos(gq).length);
  confere('o 5º recruta vai para um esquadrão, não para a guarda', r[4].sq && r[4].sq !== gq);
  confere('a guarda não tirou ninguém do esquadrão inicial', G.ativos(sqInicial).length === n0);
  confere('a guarda é um esquadrão parado no QG, sem batalhão nem missão', gq.estado === 'guarnição' && gq.guarda === base && !gq.bat && !gq.missao);
  roda(P, 120);
  confere('a guarda não sai do QG', gq.estado === 'guarnição' && gq.guarda === base);
  const casa = reg.edificios.filter(e => e.tipo === 'lider' && e !== base && !e.dono && Math.hypot(e.x - base.x, e.z - base.z) > 150).sort((a, c) => Math.hypot(a.x - base.x, a.z - base.z) - Math.hypot(c.x - base.x, c.z - base.z))[0];
  G.tomaEdificio(P, casa, eu);
  for (let i = 0; i < 4; i++) G.recrutaMercenario(P, eu);
  const aCam = G.aCaminhoDaGuarda(P, eu, casa);
  confere('base avançada: os soldados andam até lá (não aparecem na hora)', (aCam > 0 || !!G.esquadraoDaGuarda(eu, casa)) && (!G.esquadraoDaGuarda(eu, casa) || aCam === 0 || G.ativos(G.esquadraoDaGuarda(eu, casa)).length < 3), 'a caminho ' + aCam);
  roda(P, 900, () => G.esquadraoDaGuarda(eu, casa) && G.ativos(G.esquadraoDaGuarda(eu, casa)).length === 3);
  const ga = G.esquadraoDaGuarda(eu, casa);
  confere('base avançada: guarda de 3 depois da caminhada', !!ga && G.ativos(ga).length === 3, ga && G.ativos(ga).length);
  const sol = G.ativos(ga).slice();
  G.tomaEdificio(P, casa, P.faccoes.find(f => !f.jogador && !f.governo));
  G.completaGuardas(P, eu);
  confere('base perdida: os sobreviventes viram reserva', sol.every(s => s.vida === 'reserva' && eu.reserva.includes(s) && !s.sq) && !G.esquadraoDaGuarda(eu, casa));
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

console.log('== 6ª rodada: a guarda fora da conta do batalhão, soldado anda, reserva e motorista protegidos');
{
  const reg = G.geraRegiao(semente), P = G.criaPartida(reg); P.dificuldade = 'normal';
  const eu = G.criaFaccao(1, 'Jogador', 0xf2b233, { jogador: true });
  const base = reg.edificios.filter(G.podeComecar).find(e => e.zona.tipo === 'vila') || reg.edificios.filter(G.podeComecar)[0];
  G.fundaFaccao(P, eu, base); eu.recursos.dinheiro = 50000; const [b] = G.batalhoesDe(P, eu);
  for (let i = 0; i < 6; i++) G.recrutaMercenario(P, eu);
  const gq = G.esquadraoDaGuarda(eu, base);
  confere('guarda do QG cheia (4)', G.ativos(gq).length === 4);
  const total = G.soldadosDe(P, b).length;
  confere('a guarda não conta no total do batalhão', G.ativos(gq).every(s => G.daGuarda(s)) && G.soldadosDe(P, b).every(s => !G.daGuarda(s)) && total === 2 + 0 || G.soldadosDe(P, b).length === G.soldadosDe(P, b).filter(s => !G.daGuarda(s)).length, 'total sem guarda ' + total);
  b.minimo = { soldados: 6 }; b.proximoRecruta = 0; const n0 = G.soldadosDe(P, b).length; roda(P, 30);
  confere('com a guarda cheia o batalhão ainda recruta reposição até o mínimo', G.soldadosDe(P, b).length > n0 || n0 >= 6, n0 + ' -> ' + G.soldadosDe(P, b).length);
  // reserva: quem tem pedido ou é motorista não vai para a guarda
  gq.membros[0].vida = 'morto'; const falta0 = G.ativos(gq).length;
  const r1 = G.recrutaMercenario(P, eu); const rs = r1.sq; if (rs) { rs.membros = rs.membros.filter(m => m !== r1); r1.sq = null; } r1.vida = 'reserva'; r1.esperaEm = base; r1.bat = b; r1.x = base.x; r1.z = base.z; eu.reserva.push(r1);
  const r2 = G.recrutaMercenario(P, eu); const rs2 = r2.sq; if (rs2) { rs2.membros = rs2.membros.filter(m => m !== r2); r2.sq = null; } r2.vida = 'reserva'; r2.esperaEm = base; r2.bat = b; eu.reserva.push(r2); r2.pedido = { tipo: 'transferir', destino: 'novo' };
  const r3 = G.recrutaMercenario(P, eu); if (r3.sq) { r3.sq.membros = r3.sq.membros.filter(m => m !== r3); r3.sq = null; } r3.vida = 'motorista'; if (!eu.reserva.includes(r3)) eu.reserva.push(r3);
  G.completaGuardas(P, eu);
  confere('o soldado da reserva sem pedido completa a guarda; com pedido ou motorista não é puxado', r2.vida === 'reserva' && r2.pedido && r3.vida === 'motorista', 'r1 ' + r1.vida + ' r2 ' + r2.vida + ' r3 ' + r3.vida);
}
{
  // pedeAjuda não puxa a guarda; guarda de rival não passa do número; sem reemissão infinita
  const { reg, P, eu, base, b } = novaPartida(semente, 6);
  const gq = G.esquadraoDaGuarda(eu, base); const longe = reg.edificios.find(e => Math.hypot(e.x - base.x, e.z - base.z) > 200 && Math.hypot(e.x - base.x, e.z - base.z) < 400);
  const outro = G.esquadroesDe(P, b)[0]; outro.combate = false; const ant = gq.ordem; gq.combate = false;
  const ajudado = G.novoEsquadrao(P, eu, longe, ['lider', 'fuzileiro', 'fuzileiro', 'fuzileiro'], { nome: 'Pede' }); ajudado.bat = b;
  let puxou = false; P.ouvintes.push((t, d) => { if (t === 'vaiajudar' && d.sq === gq) puxou = true; });
  G.pedeAjuda(P, ajudado);
  confere('pedeAjuda não puxa a guarda da base', !puxou);
  // outro esquadrão amigo guarnece o QG: a guarda não reemite ordem sem fim
  let ordens = 0; P.ouvintes.push((t, d) => { if (t === 'ordem' && d.sq === gq) ordens++; });
  gq.estado = 'parado'; gq.guarda = null; gq.x = base.x + 20; gq.z = base.z; outro.x = base.x; outro.z = base.z; outro.guarda = base; outro.estado = 'guarnição';
  for (let i = 0; i < 40; i++) { gq.proximaMissao = 0; G.pensaMissao(P, gq); roda(P, 1); }
  confere('guarda ao lado de outro esquadrão no prédio: no máximo 2 ordens em 40 s (sem reemissão)', ordens <= 2, ordens + ' ordens');
}
{
  // guarda de rival não passa do número quando o ferido volta do tratamento
  const { reg, P, eu, base, b } = novaPartida(semente, 4);
  const rival = P.faccoes.find(f => !f.jogador && !f.governo); rival.recursos.dinheiro = 50000;
  for (let i = 0; i < 6; i++) G.recrutaMercenario(P, rival);
  const g = G.esquadraoDaGuarda(rival, rival.base);
  confere('rival: guarda do QG com 4', !!g && G.ativos(g).length === 4, g && G.ativos(g).length);
  const s = G.recrutaMercenario(P, rival); const ex = s.sq;
  confere('rival: o 5º recruta não entra na guarda', !s.sq || s.sq !== g);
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

console.log('== 8ª rodada: temporário sem batalhão, ferido curado na guarda cheia, retomar prédio próprio perto do posto');
{
  const { reg, P, eu, base, b } = novaPartida(semente, 4);
  const s = G.recrutaMercenario(P, eu); const alvo = reg.edificios.filter(e => e.tipo === 'lider' && e !== base && !e.dono)[0]; G.tomaEdificio(P, alvo, eu);
  const guarda = G.esquadraoDaGuarda(eu, base);
  s.x = base.x + 200; s.z = base.z; if (s.sq) { s.sq.membros = s.sq.membros.filter(m => m !== s); s.sq = null; } s.vida = 'reserva'; s.esperaEm = base; eu.reserva.push(s);
  const t = G.mandaParaGuarda(P, s, alvo);
  confere('temporário a caminho da guarda: sem batalhão e fora dos esquadrões do batalhão', t.vaiGuarda === alvo && !t.bat && !G.esquadroesDe(P, b).includes(t));
  confere('passaSoldado recusa o soldado a caminho da guarda', G.passaSoldado(P, s, null) === false);
  // ferido curado no campo volta ao esquadrão da guarda cheia: vai para a reserva
  const cheia = G.esquadraoDaGuarda(eu, base); const antes = G.ativos(cheia).length;
  const f = G.recrutaMercenario(P, eu); if (f.sq) { f.sq.membros = f.sq.membros.filter(m => m !== f); } f.sq = null; f.sqAntes = cheia; f.vida = 'ferido';
  confere('ferido da guarda não conta como soldado do batalhão sem estar no esquadrão', G.daGuarda(f) === true);
  f.vida = 'reserva'; confere('depois de voltar à reserva deixa de contar como da guarda', G.daGuarda(f) === false);
  // retomar prédio próprio perdido perto do posto passa pela trava; prédio novo fora da área não
  const { reg: r2, P: P2, eu: eu2, base: b2base, b: bat2 } = novaPartida(semente, 8);
  const zn = r2.zonas.filter(z => z !== b2base.zona && z.chaves.length >= 3 && z.dono !== eu2)[0];
  G.ordenaBatalhao(P2, bat2, 'tomar', zn); roda(P2, 60);
  const ponto = zn.chaves[0]; G.tomaEdificio(P2, ponto, eu2);
  const q = G.esquadroesDe(P2, bat2)[0]; q.missao = { tipo: 'guarnicao', alvo: ponto, ordem: q.tarefa };
  const perto = r2.edificios.filter(e => e !== ponto && Math.hypot(e.x - ponto.x, e.z - ponto.z) < 140 && Math.hypot(e.x - ponto.x, e.z - ponto.z) > 10 && e.zona !== zn);
  const novo = perto[0]; const meu = perto[1];
  if (novo && meu) { novo.dono = null; novo.donoAnterior = null; meu.dono = null; meu.donoAnterior = eu2;
    confere('quem segura retoma prédio que era nosso a até 150 m do ponto (mesmo fora da zona)', G.tomadaPermitida(P2, q, meu) === true);
    confere('e não toma prédio novo fora da área', G.tomadaPermitida(P2, q, novo) === (novo.zona === zn)); }
  else confere('(sem prédios próximos para o teste de retomada; ignorado)', true);
}
console.log(falhas ? '\n' + falhas + ' FALHA(S)' : '\nTudo certo');
process.exit(falhas ? 1 : 0);
