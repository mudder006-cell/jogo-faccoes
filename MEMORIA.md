# Salam Aleikum (nome provisório) — Memória do projeto

Fonte: cópia da memória do projeto "joguinho" no outro site, atualizada em 17/11/2026. Importada em 18/11/2026.

## Regras de trabalho (definidas pelo Renan em 18/11/2026)
- Claude resolve sozinho com todas as ferramentas e agentes disponíveis; só aciona o Renan quando for extremamente necessário.
- Em caso de dúvida: perguntar, nunca decidir sozinho.
- Quem aprova as decisões do jogo, a partir de 18/11/2026: **Renan** (antes era a Ana; o que ela decidiu continua valendo).
- Agentes (executor, mapa, revisor) não apagam arquivos do repositório, nem relatórios antigos, sem OK do Renan. Toda ordem a um agente repete esta regra. (05/12/2026, depois de o executor da rodada 8 apagar 6 relatórios de medição sem pedir.)
- Tudo fica salvo na nuvem: repositório GitHub `mudder006-cell/jogo-faccoes` (público).

## Setor Jogo (agentes)
Chefe `chefe-jogo` + fichas em `agentes/equipes-renan/skills/chefe-jogo/`. Pacote para instalar no PC: `agentes/PACOTE-SETOR-JOGO.md`. Sincronia com o Renan OS: `agentes/PONTE.md` (o jogo propõe na caixa de saída, o PC instala).

## Design
Todas as decisões e números estão em `design.md` (atualizado em 24/11/2026, protótipo 19.3).

## Versões (regra do Renan, 05/12/2026)
- Protótipo HTML (congelado): protótipos 19.x.
- Jogo em Godot: **versão 1.0.N, em que N é o número da rodada** (rodada 7 = 1.0.7; rodada 8 = 1.0.8). A versão aparece na tela do jogo e no `versao.txt` do ramo `jogar`.
- O mapa é trabalhado num chat separado ("Jogo de facções — Mapa"), ramo `godot-mapa`; este chat cuida do combate (ramo `godot-fase1`).

## Pendências
- [x] Setor Jogo instalado no plugin equipes-renan 0.5.1 (conferido em 24/11/2026).
- [ ] Plugin 0.5.2: alinhamento DEC-021 do chefe-jogo e agente `testador-ia-jogo` (ver `agentes/CAIXA-DE-SAIDA.md`).
- [x] IA rival completa (protótipo 18).
- [x] Protótipos 19.2 e 19.3 juntados ao main em 24/11/2026 (OK do Renan).
- [x] Renan decidiu em 24/11/2026: rival zumbi desmorona (opção A, vale para o jogador) e paz recente protegida 24 h também contra a coalizão. A fazer no 19.4.
- [x] Protótipo 19.4 jogado pelo Renan e juntado ao main em 24/11/2026.
- [ ] 19.5 (mandatos, coleira, revezamento, guarnição por personalidade/postura, começo mais calmo do governo, guarda fixa nas bases) no ramo `prototipo-19-5`: feito, testado e revisado (8 rodadas até 30/11/2026); aguarda o Renan jogar e autorizar juntar ao main. Aberto: pontos tomados perdidos vazios ~35–40% (meta 25%); caixa das rivais pior com a guarda (ideia: guarda como milícia com meio salário).
- [x] GitHub voltou em 05/12/2026 (conta mudder006-cell ligada ao claude.ai). Ramos 19.5, 19.6, godot-fase1 e godot-mapa enviados. Ramo `jogar` guarda só a última versão jogável (zip + versao.txt); o Renan usa `jogar.bat`, que baixa sozinho a versão nova. A cada entrega: atualizar o zip e o versao.txt no ramo `jogar`.
- [ ] Fase 1 em Godot (ramo `godot-fase1`, worktree /home/user/jogo-faccoes-godot): rodada 5 feita em 04/12 (plano vence +20 pontos sobre sem plano; baixas 70%); rodada 7 = v1.0.7 feita em 05/12 (exercícios do sargento; plano +20 pontos sobre sem plano, meta +25 não bateu). Rodada 8 = v1.0.8 feita e revisada em 05/12 (commit a520f71; plano 57,9% contra 33,3% sem plano = +24,6; baixas 71%; coordenados 63%; espelho idêntico; ms/passo 3,4 acima da meta 3,2), publicada no ramo `jogar`. Para o Renan decidir: apagar `F8_esp.json` (espelho antigo, inválido).
- [ ] Ideias para o futuro (Renan): centros de distribuição de munição; mapa bem maior; veteranos por personalidade.
- [ ] Proposta para decidir: `propostas/2026-11-24-ia-mais-esperta-e-blindados.md` (cérebro comum, fortificar o que importa, esquadrões por missão, veículos armados).
- [ ] Pequeno: venda automática de comida aos países não avisa o jogador; botão "Vender 100" sem retorno quando o limite da hora acabou.
- [ ] Próximos: 19.1 névoa de guerra (aguarda OK; engenheiros de obras viram visíveis aqui); comércio de armas e tratados; 20 marcas e ódio.
- [ ] Aberto: propostas ao jogador ainda altas com 6 rivais (até 18 em 96 h); testes lentos (economia, recrutamento) e teste_tela quebrado.
- [x] GitHub Pages ligado pelo Renan em 24/11/2026 (ramo main, pasta raiz). Link: https://mudder006-cell.github.io/jogo-faccoes/
- Demais pontos em aberto do jogo: ver "Em aberto" no design.md.
