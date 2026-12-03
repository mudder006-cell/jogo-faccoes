Visão do jogo e decisão de motor (Claude, 03/12/2026, a partir da conversa com o Renan). Para o Renan corrigir e aprovar. Nada foi programado.

# 1. A visão, em uma frase
Você é o líder de uma facção numa guerra civil: decide o que conquistar, com quem negociar e onde pôr os recursos. Os comandantes planejam e lutam sozinhos, como gente de verdade, e você assiste a uma guerra que parece viva.

# 2. Os três níveis de quem decide
| Nível | Quem | O que decide | O que o jogador faz |
|---|---|---|---|
| Estratégia | Você (líder da facção) | Objetivos, diplomacia, economia, para onde vão as caixas de armas e munição | Dá ordens e sugestões ao batalhão |
| Operação | Líder de batalhão | **Planeja de verdade:** reconhece o terreno, escolhe por onde avançar, divide os esquadrões em papéis (prender, flanquear, reserva), muda o plano quando dá errado, segura o que tomou | Acompanha; pode sugerir, vetar ou trocar o líder |
| Tática | Sargento e soldados | Cobertura, avançar em lances, tiro de supressão, flanco, recuar, usar prédios e muros | Só assiste (e decide quem promove, quem arma) |

O erro do protótipo HTML foi o nível do meio: o líder de batalhão hoje só distribui esquadrões em ordens. É aí que o jogo tem de ganhar inteligência.

# 3. O que muda no desenho (minha proposta, além do que você pediu)
1. **Líder de batalhão como planejador.** Uma ordem ("tome o bairro X") vira um plano em fases: reconhecer → aproximar → prender o inimigo com fogo → flanquear → assaltar → consolidar (milícia e fortificação). Cada fase tem condição de sucesso e de falha; quando falha, ele replaneja e te conta por quê. Personalidade e experiência mudam o plano (o cauteloso reconhece mais; o agressivo assalta cedo).
2. **Combate de verdade.** O soldado procura cobertura (muro, carro, janela), sabe que está sob fogo (supressão: abaixa, erra mais, não avança), o esquadrão anda em lances (metade cobre, metade avança), o metralhador prende, o granadeiro tira o inimigo do prédio. Nada de "todo mundo parado atirando".
3. **Memória de experiências** (é possível). O líder e os veteranos guardam lições por lugar e por situação: "na rua do mercado perdemos 4 homens para uma metralhadora no 2º andar". Da próxima vez ele evita aquela rua, pede granadeiro ou flanqueia. As lições se apagam com o tempo e passam aos novos (o veterano ensina). Isso também dá história: o soldado que sobreviveu a 3 batalhas tem lembranças na ficha.
4. **Economia por caixas e saque.** Você compra caixas (de fuzis, de munição, de RPG) em vez de armas uma a uma. Arma de inimigo abatido e depósito capturado vêm para você. Simplifica a gestão e torna cada vitória útil.
5. **Mapa maior sem mais soldados.** Mais espaço entre as frentes, o que exige transporte (picape, caminhão) e dá sentido à névoa e ao reconhecimento.
6. **Imersão:** som de cada arma (próximo e distante), soldados animados, impacto em parede, fumaça, câmera que desce até a batalha.

# 4. O motor: minha recomendação é o Godot 4
| | Godot 4 (recomendado) | Unity | Continuar no HTML |
|---|---|---|---|
| Custo | Grátis, sem taxa | Grátis até certo faturamento; regras de licença já mudaram | Grátis |
| Jogo no Windows | Gera .exe | Gera .exe | Navegador |
| Mapa grande, IA, animação, som, visão (raios), caminhos (navegação) | Já vêm prontos | Já vêm prontos | Tudo feito à mão (é onde travamos) |
| Eu consigo programar e testar sozinho | **Sim:** tudo é texto (cenas e scripts), roda sem tela para testes | Difícil: o editor e a licença exigem uso manual | Sim, mas no limite |
| Veículos, drones, tanques no futuro | Física e veículos prontos | Prontos | Muito trabalho |

O HTML não era o único problema: a IA de combate e a do batalhão seriam fracas em qualquer motor do jeito que foram desenhadas. O Godot resolve o limite técnico (visual, som, mapa, desempenho, ferramentas); o redesenho da IA (seção 3) resolve o "parado e engessado". As duas coisas juntas.

Gráficos e sons: pacotes grátis com licença livre (ex.: Kenney, Quaternius, sons CC0). Pacotes pagos melhores existem; só com seu OK e orçamento.

# 5. Plano em fases (cada fase termina com algo que você joga)
1. **Fase 0, alinhamento (agora):** você aprova esta página. O protótipo HTML fica congelado como referência de regras; o `design.md` continua sendo a fonte das decisões.
2. **Fase 1, prova de combate (1 a 2 semanas):** um bairro, 2 grupos de 2 a 3 esquadrões, cobertura, supressão, lances, flanco, sons e armas visíveis. Você joga e responde: "isso é imersivo?". É o teste mais importante, e é barato.
3. **Fase 2, o líder de batalhão que planeja + memória:** ordens viram planos em fases; lições por lugar.
4. **Fase 3, o jogo inteiro:** mapa grande, território, milícia, névoa, economia por caixas e saque, diplomacia, governo e rivais (trazendo as regras do HTML).
5. **Fase 4, veículos, drones e tanques.**

# 6. Equipe (você autorizou criar agentes)
- **Engenheiro Godot** (código), **IA tática** (desenho e ajuste do comportamento), **Arte e som** (só material grátis e com licença registrada), **Testador Godot** (simulações sem tela, como o testador de hoje). Entram pela Caixa de Saída, como o resto da equipe.
- "Sites separados por mecânica" vira **cenários de teste dentro do Godot**: um campo só de combate, um só de veículos etc., cada um jogável sozinho.

# 7. O que preciso de você
1. Aprovar (ou corrigir) esta página.
2. Liberar que eu rode o Godot aqui (baixei, mas o sistema pediu sua autorização para executar).
3. Reconectar o GitHub (o envio está bloqueado desde 26/11).
4. Para jogar, você só baixa o .exe que eu gerar; instalar o Godot é opcional.
