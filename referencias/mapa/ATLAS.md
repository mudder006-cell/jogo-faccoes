# Atlas de referências do mapa (Salam Aleikum)

Regras para o gerador de mapa tiradas de imagens de satélite reais, da região que vai do Marrocos ao Afeganistão e do Iêmen à Turquia. O país do jogo é inventado. Aqui ficam só as medidas e as regras; nenhuma imagem foi copiada.

Referência visual: Esri World Imagery (só consulta; nenhuma imagem incluída).

- **Registro completo, lugar por lugar:** `LUGARES.md`. São 107 linhas: 55 lugares e de 1 a 3 zooms em cada um.
- **Como foi medido:** em cada lugar olhei um quadro de conjunto em z15 (3 a 4,7 km de lado) e um de detalhe em z17 (cerca de 750 a 880 m). Em quatro cidades velhas olhei também z18 (cerca de 250 m). Todos os números são **estimados a olho** sobre a imagem, com a escala conhecida. O erro é de ±1 a 2 m nas ruas vistas em z17, ±5 m nas vistas em z15 e ±20% nos tamanhos de quarteirão e de lote. A altura sai da sombra, contando 3 m por andar. Consulta feita em 04/12/2026; a data de cada foto não é informada.
- **Como ler as tabelas:** "mín – típico – máx" é a faixa que vi. O gerador deve sortear perto do "típico" e só às vezes chegar às pontas.

---

## Escala de acesso por largura de rua (vale para todas as categorias)

| largura livre | quem passa | linha de visão típica | o que é no jogo |
|---|---|---|---|
| < 2 m | infantaria em fila única | 5–20 m (curvas a cada 10–30 m) | beco de medina; só a pé; granada > fuzil |
| 2–4 m | infantaria, moto, carroça | 15–50 m | beco largo / rua de vila; nenhum veículo de 4 rodas |
| 4–6 m | carro pequeno, picape, em mão única | 30–100 m | rua de cidade velha ou de bairro informal |
| 6–10 m | caminhão, blindado leve, 2 carros | 100–300 m | rua de bairro em grade |
| 10–20 m | 2 faixas + estacionamento | 200–600 m | rua principal, estrada de vila |
| 20–40 m | 4–6 faixas, canteiro | 500–2000 m | **avenida = área de morte**; atravessar exige fumaça ou cobertura |
| > 40 m | rodovia dupla, trevo, corniche | 1–3 km | linha de frente natural; só se atravessa com apoio |

---

## 1. Cidade velha / medina

**Lugares:** Fez, Marrocos (34.0629, -4.9754); Sanaa, Iêmen (15.3544, 44.2159); Damasco, Síria (33.5105, 36.3057); Yazd, Irã (31.8974, 54.3700); Kairouan, Tunísia (35.6785, 10.1033); Shibam, Iêmen (15.9257, 48.6241); Mosul velha, Iraque (36.3420, 43.1300, olhada antes).
Folhas: `01a_cidade_velha.png` e `01b_cidade_velha.png`.

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| tamanho do núcleo velho | 0,36 × 0,26 km (Shibam) – 1,5 × 1 km – 2,2 × 1,2 km (Fez) | quase sempre oval ou retangular, com borda nítida |
| largura de beco | 1 – 2,5 – 4 m | em Fez, muitos becos ficam cobertos pelos beirais |
| largura de rua interna | 3 – 5 – 8 m | 1 ou 2 eixos retos (suq) atravessam o núcleo |
| rua/avenida de borda | 15 – 25 – 30 m | contorna o núcleo onde antes havia muralha |
| quarteirão (entre ruas que passam carro) | 30 – 60 – 100 m | irregular |
| casa (lote) | 8 – 12 – 25 m | casa de pátio 12–25 m; casa-torre 8–15 m |
| construído | 75 – 88 – 95 % | |
| pátios | 0 – 12 – 20 % da área | Fez, Damasco e Yazd: 1 pátio por casa, de 3 a 12 m. Sanaa e Shibam: quase nenhum pátio |
| altura | 1 – 2/3 – 8 andares | Yazd e Kairouan 1–2; Fez e Damasco 2–4; Sanaa 4–7; Shibam 5–8 |
| cor dominante | ocre de barro (Yazd, Shibam) · branco de cal (Kairouan) · bege e rosa (Fez) · pedra escura e marrom (Sanaa, Mosul) | |
| espaço aberto interno | praça de 15–60 m; pátio da mesquita grande de 40 × 60 a 120 × 50 m; hortas de 30–80 m (Sanaa) | |

**Regras de geração**
1. Gere o núcleo velho como uma mancha oval de 0,8 a 1,5 km com borda dura: um anel (muralha, avenida de 15–30 m ou as duas coisas) separa o núcleo do resto.
2. Dentro do núcleo, crie 1 ou 2 eixos que cruzam de portão a portão (4–8 m, o mercado). Dos eixos saem ruas de 3–5 m e delas saem becos de 1,5–3 m sem saída. Faça uma curva ou quebra a cada 15–40 m.
3. Ponha a mesquita grande junto do eixo principal, num lote de 60 × 40 a 150 × 100 m com pátio aberto. O mercado (suq coberto e khans de ~40 × 40 com pátio) fica colado a ela.
4. Preencha com casas de 10–20 m coladas umas nas outras, com 85–90% de área construída. Escolha o "estilo" por região: casas de pátio baixas (1–3 andares, pátio de 3–12 m) ou casas-torre (4–8 andares, sem pátio, com hortas internas de 30–80 m).
5. Em cada 500–900 m, deixe uma avenida moderna reta (20–35 m) cortando o núcleo, como em Yazd e Mosul. Ela divide o labirinto em "ilhas".
6. Os telhados são contínuos e planos. Marque no mapa uma camada de telhado andável no núcleo.

---

## 2. Cidadela / centro histórico com morro

**Lugares:** Alepo, Síria (36.1988, 37.1626); Erbil, Iraque (36.1922, 44.0099); Arg-e Bam, Irã (29.1150, 58.3662); Karak, Jordânia (31.1834, 35.7042); Kawkaban, Iêmen (15.5000, 43.8972). Herat (Afeganistão) foi tentada, mas não identifiquei a cidadela com segurança.
Folhas: `02a_cidadela.png` e `02b_cidadela.png`.

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| tamanho do topo | 220 × 100 (Karak) – 300 × 200 – 430 × 340 m (Erbil) | elipse (tell) ou retângulo (forte) |
| altura acima da cidade | 20 – 30/40 – 200 m | tell de 30–40 m; esporão ou mesa de 100–200 m |
| faixa de encosta + fosso | 20 – 40/60 – 80 m | Alepo: o fosso aparece como um anel verde de ~20–30 m |
| acessos ao topo | 1 – 1 – 2 | 1 ponte ou rampa, quase sempre do lado do mercado |
| anel viário no pé | 12 – 15/25 – 30 m | contorna o morro inteiro |
| praça no pé | 60 × 40 – 100 × 60 – 150 × 100 m | fica diante do portão |
| muralha (Bam) | torres a cada 30–40 m; muro de ~450 × 400 m | fosso seco por fora |
| anéis da cidade em volta | Erbil: anéis a ~400, ~900 e ~1500 m do centro | ruas radiais saem do pé do morro |

**Regras de geração**
1. Toda cidade grande tem 0 ou 1 cidadela. Ponha-a no meio do núcleo velho (tell) ou na ponta de um esporão, com vale de dois lados (Karak) ou paredão de um lado (Kawkaban).
2. Desenhe a cidadela como elipse de 250–450 m de eixo maior, 20–40 m acima da cidade, cercada por encosta e fosso de 40–60 m e por um anel viário de 12–25 m.
3. Dê ao topo só 1 acesso (ponte ou rampa) e ponha a praça do mercado (60–150 m) diante dele.
4. Na cidade em volta, use ruas radiais que saem do pé da cidadela e 2 a 4 anéis concêntricos, a cada 400–600 m.
5. Dentro da cidadela: casas antigas meio vazias, ruínas e 1 ou 2 prédios grandes (mesquita, palácio). Construído: 50–75%.

---

## 3. Bairro moderno em grade (prédios de 2 a 8 andares)

**Lugares:** Amã, Shmeisani, Jordânia (31.9720, 35.8992); Bagdá, Mansour, Iraque (33.3179, 44.3477); Teerã, centro, Irã (35.7231, 51.4091); Cabul, centro, Afeganistão (34.5303, 69.1713); Sanaa nova, Iêmen (15.3584, 44.2090; só em z15).
Folha: `03a_bairro_moderno.png` (Cabul está na `04b`).

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| rua local | 6 – 8/10 – 14 m | Teerã 6–8 m; Amã 10–14 m |
| avenida | 20 – 30 – 60 m | com canteiro central acima de 30 m |
| distância entre avenidas | 300 – 500 – 900 m | forma "superquadras" |
| quarteirão | 40 × 150 – 50 × 200 – 100 × 250 m | comprido e estreito (2 fileiras de lotes de costas) |
| lote | 10 × 20 – 15 × 25 – 25 × 30 m | |
| prédio | 10 × 15 – 15 × 20 m | Amã: prédio solto no lote, recuo de 3–5 m; Teerã: fachada contínua |
| construído | 50 – 65 – 90 % | Amã 50%, Bagdá 65%, Teerã 85–90% |
| quintal | quintal de fundo em faixa de ~10 m dentro do quarteirão (Teerã); quintal na frente (Bagdá) | |
| altura | 2 – 4 – 8 andares | Bagdá 2–3; Amã 3–6; Teerã 4–6; Cabul 2–8 |
| grandes lotes murados | 1 a cada 0,5–1 km²; 100 × 100 a 300 × 600 m | escola, ministério, parque, quartel |
| traçado | grade reta (Bagdá, Teerã) ou grade curva que segue o morro (Amã) | |

**Regras de geração**
1. Divida a área em superquadras de 300–900 m cercadas por avenidas de 20–40 m. Dentro, faça quarteirões compridos de 40–50 × 150–250 m com ruas de 6–10 m.
2. Escolha o estilo por cidade: "fachada contínua" (Teerã, 85–90% construído, 4–6 andares) ou "prédio solto" (Amã, 50%, 3–6 andares, recuos de 3–5 m).
3. Em terreno inclinado, faça a grade seguir as curvas de nível. As avenidas descem pelos vales, às vezes com viadutos.
4. Ponha 1 lote grande murado (100–300 m) a cada 0,5–1 km²: escola, ministério, parque ou quartel.
5. Na borda com a cidade velha, use uma avenida de 20–30 m como fronteira, sem transição gradual.

---

## 4. Periferia informal e expansão

**Lugares:** Cabul, encosta dos morros, Afeganistão (34.5258, 69.1631); Cairo, Boulaq al-Dakrour, Egito (30.0418, 31.1861); Sadr City, Bagdá, Iraque (33.3890, 44.4548); campo de Zaatari, Jordânia (32.2929, 36.3304).
Folhas: `04a_periferia_informal.png` e `04b_periferia_campo.png`.

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| ruela | 2 – 4 – 6 m | Cairo: ruelas compridas e paralelas que herdam a divisa das antigas roças |
| rua principal | 10 – 15 – 25 m | quase sempre um antigo caminho ou canal, torto |
| quarteirão | 20 × 60 – 30 × 100 – 60 × 150 m | |
| lote | 7 × 15 – 8 × 15 – 12 × 20 m | Sadr City: 7–8 × 15–18 m |
| construído | 35 – 85 – 95 % | campo de refugiados 35%; Cairo 95% |
| altura | 1 – 2 – 10 andares | Cairo 5–10 (cidade vertical); Sadr 1–2; Cabul no morro 1–2; Zaatari 1 |
| subida no morro (Cabul) | casas até 150–200 m acima da planície | só trilhas e escadas de 2–4 m |
| tipos | (a) informal sobre roça (Cairo); (b) grade popular planejada (Sadr); (c) encosta (Cabul); (d) campo de refugiados que vira bairro (Zaatari: oval de 2,6 × 1,6 km, blocos de 60–100 × 25–35 m, contêineres de 3 × 6 m) | |

**Regras de geração**
1. Ponha a periferia em 1 ou 2 lados da cidade: sobre a planície irrigada (tipo Cairo) e/ou nos morros (tipo Cabul). O lado do deserto recebe grade popular ou campo (Sadr, Zaatari).
2. Na periferia sobre roças, use as próprias divisas das roças como ruas. Ruelas de 3–6 m paralelas, a cada 20–40 m, e 1 ou 2 ruas tortas (antigo caminho ou canal) de 10–12 m. Densidade de 90–95%.
3. Na encosta, faça casas de barro de 8–15 m com quintal murado subindo até 150–200 m acima da planície, com trilhas de 2–4 m. A densidade cai com a altura: 60% embaixo e 30% em cima.
4. Na grade popular, use superquadras iguais de 400–500 m girada em relação ao resto, com lotes de 8 × 15 m e ruas de 8–10 m. Ponha um mercado de barracas ao longo das avenidas.
5. O campo de refugiados é uma grade rígida em forma de oval com cerca e só 1 ou 2 entradas. Depois de "anos de guerra" (fase avançada do mapa), troque barracas por casas de bloco.

---

## 5. Zona industrial, armazéns, pátios, refinaria

**Lugares:** refinaria de Homs, Síria (34.7179, 36.6435); Sahab, Jordânia (31.8857, 35.9953); Sheikh Najjar, Alepo, Síria (36.2786, 37.2478). A refinaria de Dora (Bagdá) e a de Baiji (Iraque) foram procuradas, mas não achei no recorte.
Folha: `05a_industrial.png`.

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| rua interna | 8 – 15 – 20 m | Sheikh Najjar: árvores dos dois lados |
| quarteirão | 90 × 130 – 130 × 200 – 250 × 250 m | |
| lote de fábrica | 30 × 30 – 50 × 80 – 150 × 100 m | |
| galpão | 20 × 30 – 40 × 60 – 80 × 150 m | 8–15 m de altura |
| construído | 35 – 45 – 60 % | o resto é pátio de carga e terreno vazio |
| pátio de caminhões | ~100 × 80 m com ~50 carretas | junto à rodovia |
| refinaria: tanque | 20 – 35 – 70 m de diâmetro | cada tanque ou grupo dentro de um quadrado de dique de 90–120 m |
| refinaria: área total | ~1,5 × 1 km | unidades de processo no meio, tanques em volta, ferrovia com 4–6 trilhos na borda |
| distância até o centro | 3 – 5 – 8 km | sempre junto de rodovia ou ferrovia; a refinaria fica perto do rio |

**Regras de geração**
1. Ponha a zona industrial na borda da cidade grande, do lado da rodovia principal e da ferrovia, a 3–8 km do centro. O tamanho é de 1 × 1 a 2 × 3 km.
2. Use uma grade de quarteirões de 130 × 200 m com ruas de 15–20 m, em setores separados por avenidas com rotatórias (as rotatórias são os nós).
3. Em cada lote, ponha 1 a 3 galpões e um pátio de carga. Ocupação de 35–60%. Deixe 10–20% de terrenos vazios.
4. Refinaria pequena (opcional, 1 no país): tanques de 20–70 m em diques de 90–120 m, unidades altas no meio (torres de 30–60 m), junto de rio e ferrovia. Tudo pode pegar fogo.
5. Ponha um pátio de caminhões de ~100 × 80 m e um posto de gasolina na saída da zona industrial para a rodovia.

---

## 6. Cidade pequena (20 a 80 mil habitantes)

**Lugares:** Tadmur/Palmira, Síria (34.5575, 38.2860); Saraqib, Síria (35.8679, 36.8028); Baiji, Iraque (34.9321, 43.4935); Ouarzazate, Marrocos (30.9246, -6.9063); Karak, Jordânia (31.1834, 35.7042); Rutba, Iraque (33.0398, 40.2827); Qatraneh, Jordânia (31.2422, 36.0420). Hit (Iraque) foi descartada: a foto estava coberta de nuvem.
Folhas: `06a_cidade_pequena.png`, `06b_cidade_pequena.png` e `09b_estradas.png`.

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| tamanho | 2,5 × 0,6 km (em fita) – 2 × 2 km – 3 × 3 km | |
| rua | 6 – 8/10 – 12 m | |
| eixo principal (rodovia que atravessa) | 15 – 25/30 – 40 m | quase toda cidade pequena é cortada por uma rodovia |
| quarteirão | 40 × 60 – 60 × 100 – 80 × 150 m | |
| lote | 12 × 15 – 15 × 20 – 20 × 30 m | |
| construído | 35 – 60 – 75 % | |
| pátios / quintais | 10 – 20 – 30 % | casa de pátio ou casa no meio de um quintal murado |
| altura | 1 – 2 – 4 andares | 1 ou 2 prédios de 4–5 andares no centro |
| terrenos vazios internos | 0 – 1–3 – 6 por km² | 50–150 m de lado |
| fita de casas ao longo das estradas de saída | 300 – 500 – 800 m | fileira simples de casas e lojas |
| borda | nítida no deserto (Tadmur); gradual na zona agrícola (Saraqib) | |

**Regras de geração**
1. Ponha a cidade pequena num cruzamento de estradas, num vau de rio ou numa ponta de oásis, a 8–20 km das cidades grandes.
2. Faça uma grade solta de 60 × 100 m girada a favor da estrada principal. A rodovia (25–40 m) atravessa a cidade ou passa colada nela.
3. Em cada estrada que sai, estenda uma fita de 300–800 m de casas, lojas e oficinas. Na entrada, a 0–500 m da borda, ponha 1 posto de gasolina.
4. Centro: praça ou terreno de 100 × 100 m, 1 mesquita grande e mercado. Na borda, 1 ou 2 complexos murados de 100–250 m (escola, quartel, prisão; só a forma).
5. Do lado da água, roças ou pomares encostam nas casas. Do lado do deserto, a borda é uma linha reta.

---

## 7. Vilas

**Lugares:**
- **Vale/wadi com terraços:** Kawkaban, Iêmen (15.5000, 43.8972); vila no Iêmen (15.6320, 43.9420, olhada antes); Wadi Hadramaute, Iêmen (15.9389, 48.7395). Haraz (15.0774, 43.6102) não mostrou vila.
- **Planície irrigada com canais:** perto de Hilla, Iraque (32.5156, 44.3504).
- **Montanha:** Palangan, Curdistão iraniano (35.0671, 46.6026); Imlil, Atlas, Marrocos (31.1247, -7.9198); Bamiyan, Afeganistão (34.8172, 67.8310).
- **Oásis:** Al Hamra, Omã (23.1189, 57.2786); Siwa, Egito (29.2061, 25.5199); palmeiral de Tadmur.
- **Qanat:** Kharanaq, Irã (32.3463, 54.6721) e linha de poços na planície (32.3359, 54.6597).

Folhas: `07a_vilas.png`, `07b_vilas.png` e `07c_vilas.png`.

| parâmetro | wadi / terraços | planície irrigada | montanha | oásis | qanat |
|---|---|---|---|---|---|
| tamanho do núcleo | 150–300 m | casas em fila ao longo de 0,5–2 km de estrada | 200–300 m | 300 × 150 (vila velha) a 1,5 km (cidade de oásis) | 150–300 m |
| beco / rua | 2–4 / 6–8 m | estrada de terra 5–8; estrada do canal ~10 | escadas 2–3; estrada 4–6 em zigue-zague | 2–3 / 6–8 | 2–3 / 6–8 |
| casa | 10–15 (pedra, 2–4 andares) | 15–25 com quintal murado | 8–12 em degraus, 2–3 andares | 10–15 de barro | barro, 1–2 andares |
| construído no núcleo | 60–70% | 5% na área toda | 65–70% | 85% (velha) / 20–35% (nova) | 85% |
| roças | terraços de 20–60 m com muretas; no fundo do wadi, roças de 60–150 m com diques de terra de 3–5 m | faixas de 20–40 × 200–400 m perpendiculares ao canal, com palmeiras na divisa | terraços estreitos e nogueiras no fundo do vale; em Bamiyan, retalhos de 30–60 × 80–200 m | palmeiral denso de 300–800 m regado por canal (falaj) | roças em degraus de 15–40 × 20–60 m onde a água sai |
| distância entre vilas | 1–3 km (estimado) | 0,5–2 km (casas a cada 50–200 m) | 0,5–1,5 km ao longo do vale (Imlil) | 5–50 km (isolado) | 3–10 km (estimado) |
| distância vila–estrada | 0–500 m; estrada em zigue-zague até o topo | 0 m: a vila É a estrada | 0–300 m; a vila fica 30–100 m acima da estrada | 0–500 m | 0–2 km |

**Regras de geração**
1. **Água primeiro:** gere rio, canal, wadi ou linha de qanat antes, depois as roças coladas à água, e só então a vila, na borda entre a roça e a terra seca. A vila nunca fica em cima da roça boa.
2. **Planície irrigada:** canal principal reto com estrada e fileira de árvores. Faixas de roça perpendiculares, de 20–40 × 200–400 m, com fileiras de palmeiras. Casas em fila ao longo da estrada do canal, em grupos de 3–10, a cada 0,5–2 km.
3. **Montanha:** a vila fica na encosta, 30–100 m acima do fundo do vale, com casas em degraus (o telhado de uma é o terraço da outra), 1 só estrada de acesso em zigue-zague e terraços de roça abaixo. Repita vilas a cada 0,5–1,5 km ao longo do mesmo vale.
4. **Wadi:** roças retangulares de 60–150 m com diques de terra de 1–2 m de altura no fundo plano. Leito de enchente de cascalho com 150–300 m de largura. Vila ou cidade murada sobre um monte ou na borda do paredão.
5. **Oásis/falaj:** vila velha de barro na encosta logo acima do palmeiral. Palmeiral denso de 300–800 m (visão de 10–20 m dentro dele) e casas novas soltas em volta.
6. **Qanat:** linha reta de montinhos (bocas de poço) a cada 20–30 m, saindo do pé da montanha e indo até a vila por 2–10 km. Onde a água sai ficam as roças em degraus e a vila velha.

---

## 8. Rios e margens

**Lugares:** Eufrates em Deir ez-Zor, Síria (35.3431, 40.1537); Helmand em Lashkar Gah, Afeganistão (31.5891, 64.3538); Nilo em Luxor, Egito (25.6997, 32.6390); Tigre em Mosul (36.3420, 43.1300, olhado antes) e em Baiji (34.9310, 43.4949); Orontes em Homs (34.7326, 36.6614).
Folha: `08a_rios.png`.

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| largura da água | 10 (Orontes) – 150/250 (Eufrates, Tigre) – 500+ m (Nilo) | |
| leito entrelaçado (Helmand) | 600–900 m de leito, canal de 120–150 m | barras de cascalho com arbustos |
| ilhas | 50 – 200 – 1500 m | Deir ez-Zor: ilha cultivada entre dois braços (o secundário com 60–80 m) |
| faixa verde nas margens | 20 m (juncos) – 0,5/1,5 km (roças e pomares) – 3+ km (Nilo) | |
| pontes | a cada 1 – 2 – 5 km dentro da cidade; 10–30 km fora | ponte de ~10 m de largura e 200–300 m de comprimento |
| corniche / avenida da margem | 15 – 20/25 – 30 m | só quando a cidade é grande |
| como a cidade encosta | ruas perpendiculares ao rio (Deir ez-Zor), corniche paralela (Luxor) ou pomares entre a cidade e a água (Baiji, Homs) | |

**Regras de geração**
1. O rio atravessa o mapa com meandros suaves (raio de 1–3 km). Largura: 150–250 m num rio grande ou 10–40 m num afluente.
2. Margem: faixa verde de roças e pomares de 0,5–1,5 km de cada lado e deserto ou estepe logo depois, com borda nítida.
3. Ponha 1 ou 2 ilhas cultivadas (200–1500 m) perto de cada cidade. Os braços secundários têm 60–80 m.
4. Pontes: 2 a 4 na cidade grande (10 m × 200–300 m) e 1 na cidade pequena. Fora das cidades, 1 a cada 10–30 km. Às vezes uma ponte está quebrada (vão caído).
5. A cidade grande encosta no rio com uma corniche de 20–25 m ou com bairros cujas ruas chegam perpendiculares ao rio. A cidade velha fica um pouco recuada, num terreno alto.

---

## 9. Estradas

**Lugares:** rodovia no deserto em Rutba, Iraque (33.0398, 40.2827); estrada de montanha em Mahipar, Afeganistão (34.5529, 69.4762); trevo M4/M5 em Saraqib, Síria (35.8746, 36.7891); rodovia do deserto, cidade em fita e posto de gasolina em Qatraneh, Jordânia (31.2422, 36.0420).
Folhas: `09a_estradas.png` e `09b_estradas.png`.

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| rodovia dupla | 25 – 30 – 40 m | 2 pistas de 10–12 m e canteiro de 4–10 m |
| estrada simples entre cidades | 8 – 10 – 12 m | |
| estrada de montanha | 6 – 8 – 10 m | curvas a cada 100–300 m, sem acostamento |
| estrada de vila | 4 – 6 – 8 m | em zigue-zague na encosta |
| trevo | ~500 × 500 m | alças com raio de 70–80 m |
| posto de gasolina | ~60 × 40 m (cobertura) + 1 ou 2 lojas | na entrada das cidades e a cada 20–60 km no deserto (estimado) |
| início da cidade ao longo da estrada | fita de 300 – 500 – 800 m antes do núcleo | profundidade de 1 a 2 lotes |
| cidade em fita (Qatraneh) | 2,5 × 0,5–0,8 km | estrada antiga paralela à rodovia |

**Regras de geração**
1. Ligue as 3 cidades grandes por rodovias duplas (30 m) e ligue as cidades pequenas por estradas de 8–12 m. Nos encontros de rodovias, ponha um trevo de ~500 m.
2. A cidade "começa" pela estrada. A 300–800 m do núcleo surge uma fileira de oficinas, lojas e casas de 1 a 2 lotes de profundidade, e um posto de gasolina na primeira curva ou cruzamento.
3. Na montanha, a estrada segue o rio no fundo da garganta: curvas a cada 100–300 m, paredões de 100–300 m e nenhuma rota alternativa por 5–20 km.
4. Pontos naturais de posto de controle são pontes, entradas de cidade, curvas de garganta e trevos. Ponha neles um "slot" de bloqueio (só a forma: barreira, abrigo, contêiner).
5. No deserto, a rodovia é reta por 10–50 km, com trilhas de terra saindo a cada 1–3 km para sítios e poços.

---

## 10. Infraestrutura (só formas)

**Lugares:** barragem de Mosul, Iraque (36.6299, 42.8233); barragem de Haditha, Iraque (34.2061, 42.3564); aeroporto de Seiyun, Iêmen (15.9653, 48.7889); pistas de Ouarzazate e Bamiyan (só em z15); base desértica cercada, antigo Camp Bastion, Afeganistão (31.8647, 64.2220); complexo murado em Tadmur (34.5575, 38.2860).
Folhas: `10a_infraestrutura.png` e `10b_infraestrutura.png`.

| parâmetro | mín – típico – máx | observação |
|---|---|---|
| crista da barragem | 2 – 3 – 3,5 km de comprimento; 10–15 m de largura no topo | barragem de terra com talude de jusante de 300–400 m, em degraus |
| peças da barragem | vertedouro com 8–10 comportas, casa de força junto ao rio, pátio de transformadores, vila de operários em grade | |
| pista de aeroporto pequeno | 2,5 – 3 – 3 km × 45 m | 1 taxiway, pátio de ~150 × 100 m, terminal de ~100 × 40 m |
| base cercada | perímetro de 1–5 km de lado; recintos internos de 150–300 m com muros de terra de 3–5 m | pátios de concreto de ~200 × 150 m |
| complexo murado isolado | 100 – 250 – 300 m de lado; muro duplo | escola, quartel ou prisão: só a forma |

**Regras de geração**
1. Barragem (opcional, 1 no país): no ponto onde o rio sai dos morros. Crista de 1–3 km × 10–15 m, lago a montante e casa de força mais vila de operários a jusante. A crista é a única ponte num raio de 10+ km.
2. Aeroporto pequeno: pista de 2,5–3 km, paralela ao vale ou ao wadi, a 1–3 km do centro da cidade, com roças e casas a 200–500 m da cerca.
3. Base cercada: retângulo plano de 1–3 km com muro de terra, só 1 ou 2 portões e recintos internos murados. Fica a 5–15 km da cidade, junto da rodovia.
4. Complexo murado (quartel, prisão, escola): quadrado de 100–250 m na borda de cidade pequena, com muro duplo e pátio interno.

---

## Regras para o país inventado (24 × 24 km, que depois pode crescer)

**Relevo e água**
- Faça um rio grande diagonal, de noroeste para sudeste: 150–250 m de água, meandros com raio de 1–3 km e faixa verde de 0,5–1,5 km de cada lado. Coloque 1 afluente de 10–40 m vindo dos morros.
- Ponha os morros e a montanha no canto norte ou leste, ocupando 25–35% do mapa: cristas de 300–800 m acima da planície, gargantas e vales com vilas a cada 0,5–1,5 km.
- Ponha o deserto ou a estepe no lado oposto, com 30–40% do mapa: chão aberto, wadis secos de 150–300 m, 1 ou 2 oásis e 1 linha de qanat.
- A planície irrigada é a faixa do rio (20–30% do mapa): canais retos a cada 1–2 km e roças em faixas.

**As 3 cidades grandes (cerca de 3 × 3 km cada)**, a 10–15 km umas das outras, ligadas por rodovias duplas que formam um triângulo:
- **Cidade A, do rio:** núcleo velho de ~1,2 × 0,9 km num terreno alto da margem, com mesquita grande e mercado. Tem 2 ou 3 pontes, uma ilha cultivada, corniche, bairros em grade com ruas perpendiculares ao rio e periferia informal sobre as roças, do lado de jusante.
- **Cidade B, do morro:** cidadela num tell ou esporão no centro e bairros que sobem os morros seguindo as curvas de nível, como em Amã. Informal nas encostas altas (até 150–200 m acima) e avenidas nos vales.
- **Cidade C, da borda do deserto:** cidade planejada em grade e anéis, como Erbil e Bagdá, com superquadras de 500 m. Tem zona industrial com pátio de caminhões e talvez a refinaria, aeroporto pequeno a 1–3 km, grade popular (tipo Sadr) e um campo que virou bairro.
- **Proporção típica dentro de cada cidade:** núcleo velho 10–15%, bairros em grade 35–45%, informal/popular 20–30%, industrial 5–10%, lotes murados grandes e parques 5–10%, terrenos vazios 3–5%.

**As 3 cidades pequenas (1,5–2,5 km):**
- 1 num cruzamento de estradas com trevo (tipo Saraqib);
- 1 em fita ao longo da rodovia do deserto, com posto de gasolina e forte velho (tipo Qatraneh);
- 1 na entrada da montanha ou no vau do rio, num esporão (tipo Karak).
- Ponha cada uma a 8–12 km da cidade grande mais próxima.

**Vilas:** cerca de 25 a 40 vilas no mapa inicial:
- planície irrigada, a cada 1–2 km;
- vales de montanha, a cada 0,5–1,5 km;
- 1 ou 2 oásis isolados;
- 1 vila de qanat no pé da montanha.
- Nenhuma vila em cima de roça boa; sempre na borda.

**Infraestrutura:**
- 1 barragem onde o rio sai dos morros, que pode ficar fora do primeiro 24 × 24;
- 1 aeroporto junto da cidade C;
- 1 base cercada no deserto, a 5–15 km de uma cidade;
- 1 refinaria ou zona industrial grande junto do rio e da ferrovia;
- 1 ferrovia paralela à rodovia principal.

**Para crescer:**
- Gere o mundo em blocos de 8 × 8 km. O 24 × 24 inicial são 3 × 3 blocos.
- Cada bloco novo herda o rio e as rodovias que saem pela borda e sorteia: 0 ou 1 cidade grande (só se a mais próxima estiver a mais de 10 km), 1 ou 2 cidades pequenas e 5 a 15 vilas, conforme o tipo de terreno.
- Mantenha as distâncias mínimas: cidade grande a cidade grande ≥ 10 km; cidade pequena a qualquer cidade ≥ 6 km; vila a vila ≥ 0,5 km.

---

## Implicações para o combate

1. **Largura de rua decide a arma.** Abaixo de 4 m (medina, informal) só entra infantaria e a linha de visão é de 10–50 m. Entre 6 e 10 m entra blindado leve, com visão de 100–300 m. Avenidas de 20–40 m são áreas de morte com 500–2000 m de visão: atravessar pede fumaça, túnel, ponte coberta ou ação à noite.
2. **Altura decide quem vê.** Casas-torre de 4–8 andares (Sanaa, Shibam) e prédios de 4–6 andares (Teerã, Amã) põem atiradores acima de becos e ruas. Casas de 1–2 andares (Yazd, Sadr, vilas) dão telhados baixos e contínuos, ótimos para atravessar o bairro por cima.
3. **Pátios são "salas abertas".** Uma casa de pátio é um pequeno forte com 1 porta. Khans (~40 × 40 m) e complexos murados (100–250 m) são fortes prontos. Ponha "pontos fortes" no mapa a cada 300–600 m de cidade velha.
4. **Cidadela e morros mandam.** Um tell de 20–40 m vê por cima de toda a cidade velha (~1 km). Esporões e mesas de 100–200 m veem 5+ km de planície. Tomar a cidadela exige passar por 1 acesso só (ponte ou rampa), diante de uma praça aberta.
5. **Bordas duras viram linhas de frente.** A muralha ou avenida em volta da medina, a borda reta da cidade contra o deserto, rodovias de 30–40 m e rios de 150–250 m. A linha de frente estabiliza nessas faixas.
6. **Pontes, trevos, barragens e gargantas são gargalos.** A ponte tem 10 m de largura e 200–300 m de comprimento, sem cobertura. A crista da barragem tem 10–15 m e 1–3 km. A estrada de garganta não tem desvio por 5–20 km. Quem segura um gargalo segura a região.
7. **A vegetação é a cobertura do campo.** Palmeirais (visão de 10–20 m), mata ciliar (50–150 m), fileiras de palmeiras a cada 20–40 m nas roças em faixa e diques de 1–2 m nas roças de wadi são trincheiras prontas. Fora disso o deserto é aberto por quilômetros.
8. **Zona industrial e refinaria:** galpões grandes sem janela e campos abertos entre eles. Tanques e tubos explodem e incendeiam. Torres de processo de 30–60 m são postos de observação.
9. **A periferia informal vertical (tipo Cairo, 5–10 andares) é o pior lugar para atacar:** tudo é combate por andares, a rua fica sem visão de cima e não há espaço aberto para pouso ou reunião.
10. **Ruína muda o mapa.** Várias imagens mostram casas em ruína, telhados caídos e uma ponte com vão caído (Alepo, Saraqib, Sheikh Najjar, Deir ez-Zor). O gerador deve ter um "nível de destruição" que abre vazios, bloqueia ruas com entulho e derruba pontes.
