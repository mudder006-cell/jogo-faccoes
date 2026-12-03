Fase 1, prova de combate em Godot 4 (Claude, 03/12/2026). Segue a visão aprovada (`propostas/2026-12-03-visao-e-motor.md`). Números são provisórios. Objetivo único: o Renan jogar e responder "isso é imersivo?". Não é o jogo inteiro.

# 1. O que o Renan vê
Um bairro (cerca de 400 x 400 m) com ruas, casas de 1 a 3 andares com portas e janelas, muros, carros abandonados e entulho. Dois lados:
- **Azul (jogador):** líder de batalhão na base, 3 esquadrões de 6 (sargento + 5).
- **Vermelho (defensor):** 2 esquadrões espalhados em casas e atrás de muros, e 1 de reserva.
O jogador dá uma ordem ao seu líder: "tome este quarteirão" (clica na área). Depois só assiste: pausa, velocidade 1x, 2x e 4x, câmera livre que desce até o nível do soldado.

# 2. Os três níveis da IA
**Líder de batalhão (na base, não luta).**
- Sabe onde estão os esquadrões dele e só o que foi visto ou relatado do inimigo (contatos com idade; névoa simples).
- Monta um plano em fases: **aproximar → prender (base de fogo) → flanquear → assaltar → consolidar**.
- Dá um papel a cada esquadrão: prender, manobrar (flanco), reserva.
- Escolhe o eixo do flanco pelo terreno: rota coberta, longe das linhas de tiro conhecidas, evitando lugares de perigo da memória.
- Replaneja quando um esquadrão fica sem condição de lutar, quando aparece um inimigo novo ou quando a fase trava por mais de X minutos.
- Escreve o plano em português num painel ("Fase 2: Esq. 1 prende a casa amarela; Esq. 2 flanqueia pela ruela leste; Esq. 3 em reserva").

**Sargento (na luta).**
- Recebe o papel e decide como cumprir: escolhe posições de cobertura e avança em **lances** (metade cobre, metade corre de cobertura em cobertura).
- Manda tiro de **supressão** contra onde está o inimigo, mesmo sem vê-lo.
- Põe o metralhador onde enxerga o alvo. Usa o granadeiro contra quem está em prédio.
- Recua para cobertura se as baixas ou a supressão ficam altas. Relata contatos ao líder.
- Também luta e pode morrer; aí o soldado com mais liderança assume.

**Soldado.**
- Busca cobertura: pontos de cobertura gerados a partir de muros, cantos, janelas e carros, com a direção que protegem.
- Fica **suprimido** sob fogo: abaixa, atira pior e não avança.
- Tem moral, munição e recarga, e pode ficar ferido ou morrer. Atributos simples, como no HTML: pontaria, reação e coragem.

# 3. Memória de experiências (versão inicial)
- O líder guarda "lições" por lugar (células de cerca de 10 m): perigo onde perdeu gente, de onde veio o tiro, se o flanco funcionou.
- As lições pesam no próximo plano (evitar rua perigosa, preferir o flanco que deu certo) e se apagam com o tempo.
- A demo tem **rodadas seguidas no mesmo mapa** para o Renan ver o líder aprendendo.

# 4. Imersão (mínimo desta fase)
- Som por tipo de arma: fuzil, metralhadora, lança-granadas e explosão, com perto e longe diferentes. Gerado por síntese ou de pacotes grátis (licença registrada).
- Traçante, clarão no cano, poeira no impacto, fumaça da granada.
- Soldado com arma visível, de pé, agachado e deitado. Modelos simples (low-poly) primeiro.

# 5. Técnica
- Godot 4.3, renderizador de compatibilidade (roda em PC fraco), GDScript.
- Projeto na pasta `godot/` do repositório, ramo `godot-fase1`.
- Simulação separada da tela e **determinística por semente**, para testar sem tela: uma cena roda N combates em modo headless e grava números.
- Caminhos: grade (AStarGrid2D) ou NavigationServer; escolha do executor, registrada.
- Linha de visão e tiro por raios na física.
- Entrega ao Renan: um `.exe` para Windows (exportado aqui) e capturas.

# 6. Como medir se está bom (o testador mede)
- % do tempo que os soldados sob fogo passam em cobertura (meta ≥ 70%).
- % dos assaltos que tiveram um esquadrão prendendo e outro flanqueando (meta ≥ 60%).
- Distância média da rota do flanco às linhas de tiro conhecidas.
- Rodada 2 contra rodada 1 no mesmo mapa: menos baixas no mesmo lugar perigoso (efeito da memória).
- Desempenho: ≥ 60 quadros por segundo com 36 soldados no PC comum (aqui só dá para medir a parte da simulação).
- O teste final é o Renan jogar.
