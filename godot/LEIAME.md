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

## Números provisórios
Todos em `sim/constantes.gd` (comentados): tamanho de célula/mapa, passo 0,25 s, armas (dano, cadência, pente, recarga), pontaria e queda com distância, multiplicadores de cobertura/postura, supressão, moral, granada (raio 5 m, dano 48, 4 por granadeiro), lance de 20 m, limites de recuo, tempos do líder (fase travada 180 s, prender 12 s antes do flanco), raio do flanco 42 m, pesos de perigo/exposição na rota, memória (célula 10 m, decaimento 0,85 por rodada). Atributos: azul pontaria 0,45-0,85, vermelho 0,25-0,6.

## O que falta / limitações
- Sons não foram ouvidos por mim (ambiente sem áudio); traçante, poeira e fumaça só vistos em captura estática.
- Simulação em 2D: casas de vários andares são só visuais; ninguém sobe de andar.
- Sem médico, sem rendição, sem veículos; ferido nunca se recupera.
- Memória de "de onde veio o tiro" usa a posição real do atirador (o líder não precisa tê-lo visto): simplificação.
- Equilíbrio provisório: o defensor leva vantagem; o azul vence cerca de 1/4 a 1/3 das batalhas.
- Desempenho medido só na simulação (~0,9 ms por passo); render não medido em PC real.
- Nova ordem/rodada reiniciam o plano; sem seleção de esquadrão pelo jogador.
