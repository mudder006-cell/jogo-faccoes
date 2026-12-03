# Salam Aleikum - Fase 1: prova de combate (Godot 4.3)

## Como jogar
Abra o `.exe` (ou `godot --path godot/`). Clique num quarteirão (fica amarelo): o líder recebe "tome este quarteirão". O defensor está no centro do bairro (quarteirão 4,5 é o padrão do teste). Depois só assista; o painel da esquerda mostra o plano do líder em fases e o que cada sargento faz.

## Teclas
WASD/setas: câmera (Shift mais rápido) | botão direito/meio: arrastar | roda: zoom (desce até o soldado) | Q/E: girar
Clique esquerdo em soldado: seleciona; F: segue | Espaço: pausa | 1/2/4: velocidade | R: telhados | V: névoa
N: nova rodada no mesmo mapa (o líder aprende) | M: mapa novo | O: nova ordem | H: ajuda

## Estrutura
`sim/` simulação pura (determinística por semente) | `ia/` líder, sargento, soldado | `tela/` 3D, HUD, efeitos, sons | `testes/` teste headless (`rodar_testes.gd`) e capturas (`foto.gd`)
Teste: `godot --headless --path godot/ --script res://testes/rodar_testes.gd -- n=18 mapas=10 rodadas=3` grava `testes/resultado.json`.

## Como o tiro funciona agora (passos 1 a 4)
- **Bala de verdade (`sim/mundo.gd` `dispara`, `sim/mapa.gd` `raio3`):** cada bala é um raio 3D que sai do cano com erro angular (desvio-padrão em radianos, sorteado com o rng da simulação) e segue até bater na geometria do mapa ou num corpo. Escolha registrada: o raio é calculado na própria simulação (grade 2D percorrida por DDA com altura Z), sem física da Godot, então roda sem tela e é determinístico.
- **Geometria:** parede por andar (3,2 m cada), janela (vão de 0,9 a 2,1 m em cada andar), porta (até 2,4 m), lajes entre andares, muro 1,2 m, carro 1,5 m, entulho 0,8 m, escombro 0,4 m. Corpo: 1,75 m de pé, 1,15 agachado, 0,5 deitado ou abrigado sem atirar. Tiro que erra passa perto e suprime (até 3 m da trajetória ou do ponto de impacto).
- **Exposição ao atirar:** quem está abrigado e atira fica de pé por 0,6 s (`EXPOE_DEPOIS`); só nesse intervalo cabeça e ombros acima do muro/carro (ou o tronco na janela) podem ser atingidos. Quem só se abriga fica protegido. Sob supressão atira menos (70% dos tiros cancelados acima de 0,75) e pior (erro x (1 + 1,5 x supressão)).
- **Resistência e buracos:** cada célula sólida tem material e resistência 0 a 100. Madeira/porta/chapa/lataria 30, bloco 60, tijolo duplo 100, concreto 100. Bala gasta resistência (fuzil 1,5, metralhadora 1,2 por bala, amortecida: bloco x0,8, tijolo x0,35, concreto x0,08); a chance de atravessar é 1 menos resistência/100 (+0,15 na metralhadora; concreto x0,6) e o dano que passa é 50%. Explosivo gasta de uma vez (RPG 120, granada 25) num raio de 3 m / 2,2 m. Em zero vira escombro: anda-se por cima, a vista passa, a grade A* é atualizada, e as coberturas que dependiam da célula deixam de valer. Carro vira entulho. Na tela: parede escurece com o desgaste e o buraco aparece como escombro (redesenho no máximo 1x por segundo).
- **Altura:** prédios têm 1 a 3 andares na simulação; o soldado tem `andar`; há postos de tiro em janelas de cada andar (sobe a escada em 2,5 s por andar, abstrato). A visão é um raio 3D do olho (1,5 m + andar) até cabeça/peito do alvo; de cima vê atrás de muro baixo, prédio alto bloqueia. Visão subiu de 75 para 160 m e audição de 100 para 220 m (proposta: bairro de 400 m; em campo aberto 160 m já cobre duas quadras).
- **Armas:** fuzil, metralhadora (3 balas por rajada), lança-granadas (4 granadas, raio 5 m, dano 48) e RPG do antitanque (3 foguetes, raio 4 m, dano 110, alcance 25 a 150 m, 14 s entre tiros; referência: design.md "Explosões"). Granada e foguete são projéteis 3D que explodem no primeiro obstáculo; quem está no prédio do impacto sente num raio 1,3x maior; parede no meio deixa 25% do dano; fogo amigo existe e o soldado segura o tiro se há amigo a menos de raio + 2 m. O sargento aponta o RPG para inimigo conhecido em prédio/janela ou em grupo, e troca de cobertura quando a resistência da dele cai de 25%.
- **Testes de caso:** `testes/tiro_parede.gd` (parede entre atirador e alvo), `testes/altura.gd`, `testes/explosivo.gd`; câmera: `testes/camera_entradas.gd`. Capturas: `testes/foto.gd` e `testes/foto2.gd` (cenas montadas).

## Números provisórios
Todos em `sim/constantes.gd` (comentados): tamanho de célula/mapa, passo 0,25 s, armas (dano, cadência, pente, recarga), pontaria e queda com distância, multiplicadores de cobertura/postura, supressão, moral, granada (raio 5 m, dano 48, 4 por granadeiro), lance de 20 m, limites de recuo, tempos do líder (fase travada 180 s, prender 12 s antes do flanco), raio do flanco 42 m, pesos de perigo/exposição na rota, memória (célula 10 m, decaimento 0,85 por rodada). Atributos: azul pontaria 0,45-0,85, vermelho 0,25-0,6. Os números novos (dispersão, alturas, resistência, explosivos, visão) estão no fim de `sim/constantes.gd`.

## O que falta / limitações
- Sons não foram ouvidos por mim (ambiente sem áudio); traçante, poeira e fumaça só vistos em captura estática.
- Os andares são simulados só nos postos de janela (subir a escada é abstrato); não há movimento livre dentro do prédio por andar.
- Sem médico, sem rendição, sem veículos; ferido nunca se recupera.
- Memória de "de onde veio o tiro" usa a posição real do atirador (o líder não precisa tê-lo visto): simplificação.
- Equilíbrio provisório e ruim: com o tiro geométrico o defensor (em janela e atrás de muro) leva grande vantagem; nos testes o azul vence pouco (ver números no relatório). Ajustes provisórios: erro de pontaria do vermelho x2,0 e do azul x0,7, colapso por moral (lado com 6 ou menos contra o dobro desiste).
- Desempenho medido só na simulação (~0,9 ms por passo); render não medido em PC real.
- Nova ordem/rodada reiniciam o plano; sem seleção de esquadrão pelo jogador.
