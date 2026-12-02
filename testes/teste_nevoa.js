// Protótipo 19.6: névoa de guerra do jogador (lógica de visibilidade, sem tela).
// Uso: node testes/teste_nevoa.js [semente]
const fs = require('fs');
const src = require('./arquivos.js').map(f => fs.readFileSync(__dirname + '/../src/' + f + '.js', 'utf8')).join('\n');
const G = new Function(src + `return { geraRegiao, criaPartida, criaFaccao, fundaFaccao, escolhaRival, podeComecar, passoDaPartida, ativos, tomaEdificio, centroDoEsquadrao,
  NEVOA, criaNevoa, atualizaNevoa, nevoaOn, nevoaCel, nevoaVisivelPonto, nevoaSoldadoVisivel, nevoaEsquadraoVisivel, nevoaPredio, nevoaDonoDaZona, nevoaZonaVisivel, raioDoPredio, visaoDoSoldado, MUNDO, METADE };`)();
const semente = process.argv[2] || 'B2';
let falhas = 0;
const confere = (nome, ok, detalhe) => { console.log((ok ? '  ok    ' : '  FALHOU ') + nome + (detalhe ? '  [' + detalhe + ']' : '')); if (!ok) falhas++; };

function nova() {
  const reg = G.geraRegiao(semente), P = G.criaPartida(reg); P.dificuldade = 'normal';
  const eu = G.criaFaccao(1, 'Jogador', 0xf2b233, { jogador: true });
  const livres = reg.edificios.filter(G.podeComecar);
  const base = livres.find(e => e.zona.tipo === 'vila') || livres[0];
  G.fundaFaccao(P, eu, base);
  const tom = [base]; for (let i = 0; i < 2; i++) { const b = G.escolhaRival(reg, P.r, tom); if (!b) break; tom.push(b); G.fundaFaccao(P, G.criaFaccao(2 + i, 'Rival ' + i, 0xff0000), b); }
  const rival = P.faccoes.find(f => !f.jogador && !f.governo), gov = P.faccoes.find(f => f.governo);
  return { reg, P, eu, base, rival, gov, N: G.criaNevoa(reg) };
}
/* tira o jogador da jogada: só prédios dão visão (para medir os alcances) */
const semSoldados = (P, eu) => { for (const s of P.soldados) if (s.faccao === eu) s.vida = 'morto'; };
const mov = (s, x, z) => { s.x = x; s.z = z; };
const longeDe = (reg, eu, d) => reg.edificios.filter(e => e.dono !== eu && Math.min(...reg.edificios.filter(o => o.dono === eu).map(o => Math.hypot(o.x - e.x, o.z - e.z))) > d);

console.log('== Névoa: esquadrões inimigos');
{
  const { reg, P, eu, base, rival, N } = nova();
  const sqI = P.esquadroes.find(q => q.faccao === rival);
  G.atualizaNevoa(N, P, eu);
  const [bx, bz] = G.centroDoEsquadrao(sqI);
  const longe = Math.hypot(bx - base.x, bz - base.z) > 450;
  confere('rival fundada longe da base está escondida', longe ? !G.nevoaEsquadraoVisivel(N, sqI, eu) : true, 'distância ' + Math.round(Math.hypot(bx - base.x, bz - base.z)) + ' m');
  const sqEu = P.esquadroes.find(q => q.faccao === eu);
  confere('esquadrão do jogador sempre visível', G.nevoaEsquadraoVisivel(N, sqEu, eu));
  // inimigo fora de alcance (600 m de qualquer soldado e prédio seu) escondido
  const ref = G.centroDoEsquadrao(sqEu);
  const sold = sqI.membros.filter(s => s.vida === 'ok');
  const alvo = reg.edificios.find(e => e.dono !== eu && Math.hypot(e.x - ref[0], e.z - ref[1]) > 700 && Math.hypot(e.x - base.x, e.z - base.z) > 700);
  sold.forEach(s => mov(s, alvo.x, alvo.z)); G.atualizaNevoa(N, P, eu);
  confere('inimigo a mais de 700 m escondido', !G.nevoaEsquadraoVisivel(N, sqI, eu));
  // visto por soldado do jogador: o soldado vai para 100 m dele
  const meu = P.soldados.find(s => s.faccao === eu && s.vida === 'ok');
  mov(meu, alvo.x + 100, alvo.z); G.atualizaNevoa(N, P, eu);
  confere('inimigo a 100 m de um soldado do jogador aparece', G.nevoaEsquadraoVisivel(N, sqI, eu) && sold.every(s => G.nevoaSoldadoVisivel(N, s, eu)));
  mov(meu, alvo.x + 600, alvo.z); G.atualizaNevoa(N, P, eu);
  confere('soldado se afasta (600 m): inimigo some de novo', !G.nevoaEsquadraoVisivel(N, sqI, eu));
  // dentro do território: zona com controle total do jogador
  const zn = alvo.zona; const donoAntes = zn.dono; zn.dono = eu; G.atualizaNevoa(N, P, eu);
  confere('inimigo no território do jogador (zona dele) aparece, sem soldado por perto', G.nevoaEsquadraoVisivel(N, sqI, eu));
  zn.dono = donoAntes; G.atualizaNevoa(N, P, eu);
  confere('sai o controle da zona: some de novo', !G.nevoaEsquadraoVisivel(N, sqI, eu));
  G.NEVOA.depuracao = true; confere('depuração (ver tudo): aparece', G.nevoaEsquadraoVisivel(N, sqI, eu)); G.NEVOA.depuracao = false;
  G.NEVOA.ligada = false; confere('NEVOA.ligada = false: aparece', G.nevoaEsquadraoVisivel(N, sqI, eu)); G.NEVOA.ligada = true;
}

console.log('== Névoa: prédios (último estado visto)');
{
  const { reg, P, eu, base, rival, gov, N } = nova();
  const meu = P.soldados.find(s => s.faccao === eu && s.vida === 'ok');
  const e = reg.edificios.find(o => o.dono === gov && Math.hypot(o.x - base.x, o.z - base.z) > 900);
  G.atualizaNevoa(N, P, eu);
  confere('prédio nunca visto: estado "nunca", sem dono', G.nevoaPredio(N, e).estado === 'nunca' && G.nevoaPredio(N, e).dono === null);
  const cel = G.nevoaCel(N, e.x, e.z);
  confere('célula nunca vista fica escura (jaVisto = 0)', N.jaVisto[cel] === 0);
  mov(meu, e.x + 40, e.z); const mud = G.atualizaNevoa(N, P, eu);
  let v = G.nevoaPredio(N, e);
  confere('soldado chega perto: vê o dono atual (governo)', v.estado === 'agora' && v.dono === gov && mud.includes(e));
  confere('célula passa a "já vista"', N.jaVisto[cel] === 1);
  e.dano = .5;  G.atualizaNevoa(N, P, eu);
  confere('dano visto é atualizado enquanto vê', G.nevoaPredio(N, e).dano === .5);
  mov(meu, e.x + 900, e.z); G.atualizaNevoa(N, P, eu);
  v = G.nevoaPredio(N, e);
  confere('soldado vai embora: estado "lembrado" com o dono visto', v.estado === 'lembrado' && v.dono === gov);
  e.dono = rival; e.dano = .9; e.destruido = true; G.atualizaNevoa(N, P, eu);
  v = G.nevoaPredio(N, e);
  confere('prédio muda de dono e é destruído longe da vista: continua o último dono (governo), dano .5, de pé', v.dono === gov && v.dano === .5 && !v.destruido && v.estado === 'lembrado');
  mov(meu, e.x + 30, e.z); G.atualizaNevoa(N, P, eu);
  v = G.nevoaPredio(N, e);
  confere('volta a ver: aparece o dono novo (rival) e os escombros', v.dono === rival && v.destruido && v.estado === 'agora');
  const zn = e.zona; confere('dono da zona pelo conhecido: sem controle total quando não se viu tudo', G.nevoaDonoDaZona(N, zn) === null || zn.chaves.every(k => N.mem.get(k)));
  G.NEVOA.depuracao = true; const w = G.nevoaPredio(N, e); G.NEVOA.depuracao = false;
  confere('depuração mostra o estado real', w.dono === e.dono && w.estado === 'agora');
}

console.log('== Névoa: alcances de visão');
{
  const { reg, P, eu, base, N } = nova();
  semSoldados(P, eu);
  G.atualizaNevoa(N, P, eu);
  const ve = (x, z) => G.nevoaVisivelPonto(N, x, z);
  const mundo = G.METADE - 100;
  const ao = (e, d, ang) => [Math.max(-mundo, Math.min(mundo, e.x + d * Math.cos(ang))), Math.max(-mundo, Math.min(mundo, e.z + d * Math.sin(ang)))];
  const raioQG = G.raioDoPredio(P, eu, base, new Set());
  confere('QG (base) tem raio 200 m (+ andares acima do 2º)', raioQG === 200 + Math.max(0, (base.andares || 1) - 2) * 10, 'raio ' + raioQG);
  let ok1 = true, ok2 = true;
  for (let a = 0; a < 6.28; a += .8) { const [x1, z1] = ao(base, raioQG - 18, a), [x2, z2] = ao(base, raioQG + 30, a); if (Math.hypot(x1 - base.x, z1 - base.z) > raioQG - 15 || Math.hypot(x2 - base.x, z2 - base.z) < raioQG + 25) continue; if (!ve(x1, z1)) ok1 = false; if (ve(x2, z2)) ok2 = false; }
  confere('base: pontos a 18 m de dentro do alcance (200 m) visíveis', ok1);
  confere('base: pontos a 30 m além do alcance escondidos', ok2);
  // prédio comum, longe da base, com 1 andar
  const c = reg.edificios.find(e => e.dono !== eu && e.tipo === 'casa' && (e.andares || 1) <= 2 && Math.hypot(e.x - base.x, e.z - base.z) > 900 && !e.zona.chaves.includes(e));
  G.tomaEdificio(P, c, eu); semSoldados(P, eu); G.atualizaNevoa(N, P, eu);
  const r = G.raioDoPredio(P, eu, c, new Set());
  confere('prédio comum (casa de até 2 andares) tem raio 60 m', r === 60, 'raio ' + r);
  const cheio = (d) => { let n = 0, t = 0; for (let a = 0; a < 6.28; a += .5) { const x = c.x + d * Math.cos(a), z = c.z + d * Math.sin(a); if (Math.abs(x) > mundo || Math.abs(z) > mundo) continue; t++; if (ve(x, z)) n++; } return [n, t]; };
  const [n1, t1] = cheio(40), [n2, t2] = cheio(110);
  confere('prédio comum: 40 m em volta visíveis', n1 === t1 && t1 > 5, n1 + '/' + t1);
  confere('prédio comum: 110 m em volta escondidos', n2 === 0 && t2 > 5, n2 + '/' + t2);
  c.andares = 6;
  confere('prédio alto (6 andares) vê +40 m: 100 m', G.raioDoPredio(P, eu, c, new Set()) === 100);
  c.andares = 1; c.tipo = 'lider';
  confere('base avançada (casa de líder) vê 200 m', G.raioDoPredio(P, eu, c, new Set()) === 200);
  c.tipo = 'casa';
  confere('posto com milícia vê 200 m', G.raioDoPredio(P, eu, c, new Set([c])) === 200);
  const sold = P.soldados.find(s => s.faccao === eu); sold.vida = 'ok';
  const lugar = reg.edificios.find(e => Math.hypot(e.x - base.x, e.z - base.z) > 700 && Math.hypot(e.x - c.x, e.z - c.z) > 700);
  mov(sold, lugar.x, lugar.z); G.atualizaNevoa(N, P, eu);
  const vs = G.visaoDoSoldado(sold);
  confere('soldado vê o alcance de percepção (160 + 1,2 x reação)', ve(lugar.x + vs - 30, lugar.z) || Math.abs(lugar.x + vs - 30) > mundo, 'alcance ' + Math.round(vs) + ' m');
  confere('soldado não vê além do alcance + célula', !ve(Math.max(-mundo, Math.min(mundo, lugar.x - vs - 40)), lugar.z) || lugar.x - vs - 40 < -mundo);
}

console.log('== Névoa: zona (aviso e dono conhecido)');
{
  const { reg, P, eu, base, gov, N } = nova();
  const meu = P.soldados.find(s => s.faccao === eu && s.vida === 'ok');
  const zn = reg.zonas.find(z => z.chaves.length > 1 && z.dono === gov && Math.hypot(z.x - base.x, z.z - base.z) > 900);
  const [k0, ...resto] = zn.chaves;
  mov(meu, k0.x, k0.z); G.atualizaNevoa(N, P, eu);
  const vistos = zn.chaves.filter(k => G.nevoaPredio(N, k).estado === 'agora').length;
  confere('só alguns pontos da zona à vista: sem aviso de controle total', vistos < zn.chaves.length ? !G.nevoaZonaVisivel(N, zn) : true, vistos + '/' + zn.chaves.length);
  for (const k of resto) { mov(meu, k.x, k.z); G.atualizaNevoa(N, P, eu); }
  confere('dono conhecido da zona: sem ter visto todos os pontos ao mesmo tempo, mas todos lembrados = governo', G.nevoaDonoDaZona(N, zn) === gov);
  const outro = P.faccoes.find(f => !f.jogador && !f.governo);
  for (const k of zn.chaves) k.dono = outro; zn.dono = outro; mov(meu, base.x, base.z); G.atualizaNevoa(N, P, eu);
  confere('zona muda de dono longe da vista: o dono conhecido segue sendo o governo (ordem tomar/proteger usa isto)', G.nevoaDonoDaZona(N, zn) === gov && zn.dono !== gov);
  const q = P.faccoes.find(f => !f.jogador && !f.governo && f.base && f.base !== base);
  confere('QG de rival nunca visto: estado "nunca" (botão Ir até o QG desabilitado)', G.nevoaPredio(N, q.base).estado === 'nunca');
}
console.log(falhas ? '\n' + falhas + ' FALHA(S)' : '\nTodos os testes passaram');
process.exit(falhas ? 1 : 0);
