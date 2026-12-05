Mapa definitivo (Claude, 04/12/2026, a partir do pedido do Renan). **Aprovada pelo Renan em 04/12/2026:** país inventado com traços reais; 24 × 24 km para começar, mas o mapa deve crescer depois (tudo pensado para ser maior). Números provisórios.

# Pedido do Renan
"O mapa antigo ficou bem legal, mas quero maior e mais realista, parecido com cidades reais. 3 cidades grandes, umas 3 cidades pequenas entre elas e vilas como zona rural. Enorme mesmo. Inspirado em satélite do Oriente Médio (do Iêmen à Turquia, do Marrocos ao Irã/Afeganistão)."

# Proposta
1. **País inventado com traços reais** (não um país real): mistura padrões de cidades reais da região, sem copiar nenhuma.
2. **Gerado por semente** (sempre igual para o mesmo número), com regras por tipo de bairro; não desenhado à mão.
3. **Tamanho:** cerca de 24 × 24 km.
   - 3 cidades grandes (~3 × 3 km), a 8–12 km uma da outra.
   - 3 cidades pequenas (~1 km) entre elas.
   - Vilas (~200 m), estradas, um rio grande, morros e deserto.
4. **Bairros com cara própria:**
   - Cidade velha (becos em labirinto, casas com pátio, mercado coberto, mesquita com minarete).
   - Bairro novo (grade, prédios de 4–8 andares, avenidas).
   - Zona industrial (galpões, pátios).
   - Periferia (casas baixas, terrenos vazios).
   - Vila (casas de barro em grupos murados, roças irrigadas).
5. **Dois níveis de detalhe:** mapa dividido em pedaços de ~500 m; simulação completa (prédios, andares, janelas, cobertura) só onde há tropa; o resto resumido. Sem isso não roda em PC comum.
6. **Referências visuais:** prints do Google Earth enviados pelo Renan, só como estilo (imagem de satélite tem licença; não copiar).

# Etapas (cada uma termina com algo jogável)
1. Gerador de 1 cidade grande (~3 × 3 km) + 1 vila, com medida de desempenho (quadros por segundo, tempo de caminho e de tiro). Em cópia separada (ramo `godot-mapa`), sem mexer no bairro de teste do combate.
2. País inteiro: 3 grandes, 3 pequenas, vilas, estradas, rio; pedaços com nível de detalhe.
3. Juntar ao combate (depois da rodada 6) e preparar para veículos (picape, caminhão).

# Perguntas ao Renan
1. País inventado com traços reais (recomendado) ou país real?
2. 24 × 24 km está bom? (a pé, ~2 h entre cidades grandes; exige veículos)

# Decisões do Renan (05/12/2026)
1. **Mar num lado do país, com porto.**
2. **Governo na capital (cidade grande B, com o aeroporto); facções começam nas cidades pequenas e nas vilas.**
3. **Regiões: montanha no norte (cidade C, casas-torre), vale de rio no centro (cidade A, cidade velha e cidadela), deserto no sul.**

Próximo: etapa 3 do mapa (mar e porto, regiões, formas de cidade e cidadela menos redondas, bairro novo variado, relevo entre pedaços, desempenho e pontos estratégicos).
