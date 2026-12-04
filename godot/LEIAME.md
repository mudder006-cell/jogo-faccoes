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

## Tática (rodada de adaptação)
- **Rodada = mapa restaurado:** a tecla N recria o mapa a partir da semente (paredes intactas); só a memória do líder continua. O teste headless faz o mesmo em cada rodada e em cada controle.
- **Exposição (regra única):** escondido atrás de cobertura válida contra aquela direção = 0,5 m e não enxerga por cima; espiar expõe a cabeça (0,25 m acima do topo, 0,3 s); atirar mirado expõe cabeça e ombros (0,55 m acima do topo, 1,0 s). Tiro de supressão é "às cegas" (a arma sobe, o corpo não). Cobertura destruída, de outro andar ou que não protege daquela direção não vale: do flanco o soldado é visto e atingido na postura real.
- **Supressão:** abrigado com supressão acima de 0,5 não se levanta para atirar (salvo inimigo a menos de 25 m); entre 0,3 e 0,5 atira com 50% de chance. O sargento reparte o fogo de supressão por todas as posições conhecidas (uma por atirador).
- **Fumaça:** o granadeiro leva 2 granadas de fumaça (raio 7 m, 1 s para formar, 25 s de duração, bloqueia visão e não bala). O sargento pede fumaça antes de cruzar terreno aberto sob ameaça conhecida a 35-110 m; o líder pede fumaça sobre o alvo antes do assalto final.
- **Assalto final:** só quando o alvo está enfumaçado ou com 50% dos defensores próximos suprimidos (supressão >= 0,35); senão espera até 30 s. Com 3 esquadrões em condição, dois prendem e um flanqueia.
- **Flanco:** o mapa de exposição da rota usa visibilidade 3D (raio contra a geometria, olho a 2,5 m, alcance 100 m, amostra a cada 2 células) mais as lições da memória.
- **Fim da batalha (simétrico):** lado sem esquadrão em condição (força >= 2,5) perde; colapso por moral para quem sobra com 1/3 do efetivo contra o dobro; o líder azul desistir do quarteirão encerra como derrota do ataque; o azul também vence tomando o quarteirão (>= 3 dentro, nenhum vermelho dentro por 15 s). Empates aos 1200 s são contados à parte.
- **Simplificações registradas:** buraco derruba a coluna inteira da parede (todos os andares); a "perna" de cada andar é abstrata; supressão ignora balas em outro andar.

## Superioridade de fogo (rodada 3)
- **Prontidão (overwatch):** o sargento põe até 2 atiradores (nunca a metralhadora) em prontidão sobre posições conhecidas; ficam expostos (cabeça e ombros) de arma apontada e, quando alguém aparece na posição, atiram depois da reação (0,2 + 0,4 x (1 - reação) s) com erro x0,5. O defensor usa o mesmo mecanismo sobre as posições inimigas conhecidas ou um setor aberto a 35 m à frente. A metralhadora não espia: só suprime.
- **Supressão concentrada:** cada atirador recebe uma das posições conhecidas (janela, muro); posição de defensor em prédio/cobertura vale por 90 s (ele não sai do lugar). Cadência da metralhadora 0,3 s por rajada de 3, cinta de 150; erro extra do tiro às cegas 0,008 rad; supressão por bala 0,2 (era 0,12) e 70% dela vale contra quem está em cobertura. Teste `testes/supressao.gd`: uma metralhadora às cegas na janela a 60 m mantém o defensor com supressão > 0,5 por 73% de 60 s (e o fere, 80 de dano).
- **Clarão:** quem atira mirado é localizado por quem tem linha de visão 3D até ele (probabilidade 0,85 x fatores), e o contato entra no mapa do líder.
- **Explosivos:** lança-granadas alcança 120 m e RPG 160 m; usam posição conhecida parada (até 90 s).
- **Prender de longe:** com metralhadora e linha de tiro, o esquadrão que prende procura posto a 70-120 m do alvo (senão 22-90 m). O líder só manda flanquear com superioridade de fogo (o fogo inimigo que se ouve nos últimos 20 s caiu a 40% do pico) depois de 25 s em posição, ou após 90 s.
- **Cenário espelhado:** `Mundo.new(..., {"atacante": 1})` faz o vermelho atacar com 18 contra o azul defendendo com 12 (objetivo = reflexo do quarteirão padrão, bases opostas). Os líderes são genéricos por lado. `rodar_testes.gd ... atacante=1` mede; nas métricas "azul" = lado atacante.
- **Não feito:** arrastar ferido (passo 6). Ferido continua indo sozinho ao abrigo mais perto, a 2,0 m/s.

## Concentrar a força (rodada 4)
- **Isolar um grupo:** o líder agrupa os contatos (<= 30 m entre si) e ataca UM grupo por vez (o de menos contatos; empate = o mais perto). Os outros grupos conhecidos (`plano.grupo2`, atualizados a cada 2 s) são evitados na escolha dos postos de tiro (posto visto por eles leva +45 de custo), recebem fumaça do esquadrão de apoio que prende e são vigiados por 1-2 soldados em prontidão. Tomado o ponto, o líder passa ao próximo grupo conhecido (até 130 m).
- **Aproximação sincronizada:** os 3 esquadrões seguem por eixos de 38 graus de diferença até pontos a 190 m do quarteirão (fora da visão de 160 m), por rotas cobertas diferentes (a rota de cada um encarece o entorno da anterior). Quem tem caminho mais curto parte depois (atraso = diferença de comprimento / velocidade de marcha). Quando os três chegam, avançam juntos até 90 m.
- **Fumaça antes de cruzar:** antes de cada lance, se o trecho aberto é visto (raio 3D) por posição conhecida, o granadeiro joga fumaça entre o trecho e a posição e o lance espera a fumaça fechar (até 8 s). A medida conta lances com fumaça, expostos e livres.
- **Salva:** antes do flanco sair, durante 12 s os esquadrões que prendem disparam RPG e granadas (cadência 3 s) sobre todas as posições conhecidas do ponto.
- **Prender de longe:** o posto precisa de linha de tiro 3D até a ABERTURA (janela/porta/muro) onde o defensor aparece, não até o corpo; sem posto a 70-120 m, o mais longe possível.
- **Ferido não segura o esquadrão:** feridos deixaram de contar na regra "chegou ao fim da rota" e na de "em posição" (isso travava flancos por minutos).
- **Resultado honesto:** mesmo assim o ataque ainda perde quase sempre (ver relatório); os dois grupos defensivos vizinhos (50 m) causam metade das baixas cada, e o flanco/assalto raramente chega coordenado.
- **Medidas:** `testes/diagnostico.gd` (a)-(i): explosivos, supressão, exposição, distância das mortes, razão local no assalto, sincronia, fumaça, salva. `rodar_testes.gd` agora dá a razão local média, a sincronia e a memória pareada (média e desvio da diferença com memória menos controle, por mapa).

## Números provisórios
Todos em `sim/constantes.gd` (comentados): tamanho de célula/mapa, passo 0,25 s, armas (dano, cadência, pente, recarga), pontaria e queda com distância, multiplicadores de cobertura/postura, supressão, moral, granada (raio 5 m, dano 48, 4 por granadeiro), lance de 20 m, limites de recuo, tempos do líder (fase travada 180 s, prender 12 s antes do flanco), raio do flanco 42 m, pesos de perigo/exposição na rota, memória (célula 10 m, decaimento 0,85 por rodada). Atributos: os dois lados usam a MESMA faixa (pontaria 0,35-0,75, reação 0,3-0,8); qualquer diferença de qualidade é parâmetro do cenário (`bonus_qualidade_azul`/`bonus_qualidade_vermelho`, padrão 0). Os números novos (dispersão, alturas, resistência, explosivos, visão) estão no fim de `sim/constantes.gd`.

## O que falta / limitações
- Sons não foram ouvidos por mim (ambiente sem áudio); traçante, poeira e fumaça só vistos em captura estática.
- Os andares são simulados só nos postos de janela (subir a escada é abstrato); não há movimento livre dentro do prédio por andar.
- Sem médico, sem rendição, sem veículos; ferido nunca se recupera.
- Memória de "de onde veio o tiro" usa a posição real do atirador (o líder não precisa tê-lo visto): simplificação.
- **Equilíbrio (meta não atingida):** atacante 18 (3 esquadrões) contra defensor 12 (2 esquadrões, reserva opcional: `Mundo.new(..., {"reserva_vermelha": true})`), regras iguais para os dois lados. O azul vence pouco (números e causas no relatório da rodada). A vantagem de quem está abrigado é grande no modelo de exposição atual e a IA do ataque ainda não a vence.
- Desempenho medido só na simulação (~0,9 ms por passo); render não medido em PC real.
- Nova ordem/rodada reiniciam o plano; sem seleção de esquadrão pelo jogador.
