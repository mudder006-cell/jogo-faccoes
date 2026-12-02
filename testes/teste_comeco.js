// Começo de partida com o QG do jogador na cidade (cidade velha ou bairro): conta, nas primeiras 6 h e 12 h, as reações rápidas do governo
// (por motivo: passou perto, prédio atacado, combate), os contra-ataques contra o jogador, as rondas do governo em combate com o jogador,
// os soldados do jogador mortos e os pontos e prédios perdidos.
// Uso: node testes/teste_comeco.js [--src pasta/src] [--sementes B2,K7,...] [--json arquivo]
const fs = require('fs'), path = require('path');
const arg = (n, p) => { const i = process.argv.indexOf('--' + n); return i > 0 ? process.argv[i + 1] : p; };
const SRC = path.resolve(arg('src', path.join(__dirname, '..', 'src'))), SEMENTES = arg('sementes', 'B2,K7,Q4,A1,C3,D4').split(','), SAIDA = arg('json', '');
const ARQS = require('./arquivos.js');
const codigo = ARQS.map(f => fs.existsSync(path.join(SRC, f + '.js')) ? fs.readFileSync(path.join(SRC, f + '.js'), 'utf8') : '').join('\n');
const G = new Function(codigo + 'return { geraRegiao, criaPartida, criaFaccao, fundaFaccao, escolhaRival, podeComecar, passoDaPartida, HORA, ativos, batalhoesDe, esquadroesDe, ordenaBatalhao, recrutaMercenario, compra, centroDoEsquadrao, TIPOS_CHAVE, zonaDe };')();
const tot = { 6: {}, 12: {} };
const soma = (h, k, n) => { tot[h][k] = (tot[h][k] || 0) + (n || 1); };
for (const sem of SEMENTES) {
  const reg = G.geraRegiao(sem), P = G.criaPartida(reg); P.dificuldade = 'normal';
  const eu = G.criaFaccao(1, 'Jogador', 0xf2b233, { jogador: true });
  const cands = reg.edificios.filter(G.podeComecar).filter(e => e.zona.tipo === 'velha' || e.zona.tipo === 'bairro');
  const base = cands[0] || reg.edificios.filter(G.podeComecar)[0];
  G.fundaFaccao(P, eu, base);
  const tom = [base]; for (let i = 0; i < 3; i++) { const b = G.escolhaRival(reg, P.r, tom); if (!b) break; tom.push(b); G.fundaFaccao(P, G.criaFaccao(2 + i, 'Rival ' + i, 0xff0000), b); }
  const [b] = G.batalhoesDe(P, eu); eu.recursos.dinheiro = 20000; for (let i = 0; i < 12; i++) G.recrutaMercenario(P, eu); G.compra(P, eu, 'cx-bala', 20); b.minimo = { 'cx-bala': 1500 };
  const zn = reg.zonas.filter(z => z !== base.zona && z.dono !== eu).sort((a, c) => Math.hypot(a.x - base.x, a.z - base.z) - Math.hypot(c.x - base.x, c.z - base.z))[0];
  G.ordenaBatalhao(P, b, 'tomar', zn);
  const gov = P.governo, vistos = new Set(), horaAtual = () => P.tempo < 6 * G.HORA ? [6, 12] : [12];
  const jog = () => P.esquadroes.filter(q => q.faccao === eu && G.ativos(q).length);
  const perto = (sq, r) => jog().find(q => { const [a, c] = G.centroDoEsquadrao(q), [x, z] = G.centroDoEsquadrao(sq); return Math.hypot(a - x, c - z) < r; });
  P.ouvintes.push((t, d) => {
    const hs = horaAtual();
    if (t === 'contraataque' && d.contra === eu) for (const h of hs) soma(h, 'contra-ataques contra o jogador');
    if (t === 'edificio' && !d.adesao && d.antes === eu && d.fac !== eu) for (const h of hs) { soma(h, 'prédios perdidos'); if (G.TIPOS_CHAVE.includes(d.e.tipo)) soma(h, 'pontos importantes perdidos'); }
  });
  const mortos = new Set();
  while (P.tempo < 12 * G.HORA) {
    G.passoDaPartida(P, .25);
    if (Math.floor(P.tempo * 4) % 4) continue;
    const hs = horaAtual();
    for (const s of P.soldados) if (s.faccao === eu && s.vida === 'morto' && !mortos.has(s)) { mortos.add(s); for (const h of hs) soma(h, 'soldados do jogador mortos'); }
    for (const sq of P.esquadroes) {
      if (sq.faccao !== gov || !G.ativos(sq).length) continue;
      if (sq.posto && !vistos.has(sq)) {   // acabou de reagir: por quê?
        vistos.add(sq); const d = sq.ordem && sq.ordem.destino; let motivo = 'passou perto';
        if (d) { const q = jog().find(q => Math.hypot(G.centroDoEsquadrao(q)[0] - d[0], G.centroDoEsquadrao(q)[1] - d[1]) < 40); if (q) { const alvo = q.alvo || q.sub || (q.ordem && q.ordem.alvo); if (q.combate) motivo = 'combate'; else if (alvo && alvo.dono === gov) motivo = 'prédio atacado'; } }
        for (const h of hs) { soma(h, 'reações rápidas do governo'); soma(h, 'reação: ' + motivo); }
      }
      if (!sq.posto) vistos.delete(sq);
      if (sq.combate && perto(sq, 150) && perto(sq, 150).combate) for (const h of hs) soma(h, 'esquadrão-guarnição/ronda do governo em combate com o jogador (amostras de 1 s)');
    }
  }
}
console.log('Começo de partida (QG na cidade), ' + SEMENTES.length + ' sementes:');
for (const h of [6, 12]) console.log('  primeiras ' + h + ' h:', JSON.stringify(tot[h]));
if (SAIDA) fs.writeFileSync(SAIDA, JSON.stringify(tot, null, 1));
