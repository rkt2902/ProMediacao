# 01 Negócio: Revisão do mediador, extração com IA e ficha (PDF e Excel)

> **Gate 1 (30/11):** divisão aceite, mas a 004a deixa de ser só manual: inclui extração automática **sem IA** (texto dos PDFs, regras por documento, validações; OCR local só onde for fiável), que o mediador confirma. A 004b (IA) vem depois. Tipos: Automóvel, Multirriscos Habitação e Vida. Detalhe em `02-spec.md` e `docs/decisions.md`.

**Objetivo de negócio:** fechar o ciclo da fase A do piloto: o mediador (o Henrique) recebe os documentos da 003, revê, obtém uma ficha pronta e deixa de a escrever à mão. É a feature que prova (ou desmente) a promessa central: tempo poupado por pedido. Sem ela a 002 e a 003 são só uma caixa de recolha de ficheiros.

**Métrica de sucesso (fase A, medida em pedidos reais do Henrique, mínimo 15 pedidos):**
- Tempo do mediador do "documentos recebidos" até "ficha exportada" vs. o método atual (cronometrado antes: linha de base de 5 pedidos feitos à mão). Alvo: pelo menos 40% menos.
- % de campos da ficha certos sem correção (só 004b). Alvo: 85% nos campos de texto de documentos digitais; abaixo de 70% a IA não compensa e fica em modo sugestão fraca.
- Custo de IA por pedido, medido (registo por chamada). Alvo: abaixo de 0,05 EUR; o contexto estima ~0,001 USD, mas é estimativa não medida.
- Taxa de "ficha exportada sem voltar a abrir os documentos originais" (confiança): informal, por entrevista ao Henrique.
Estas três medições são exatamente os critérios de passagem A para B em `docs/decisions.md`.

**Recomendação: partir em duas.**
- **004a: revisão + ficha manual + exportação.** Aprovar ou pedir novo documento com nota (o cliente é avisado, reaproveita a 003), ficha com os campos por tipo de seguro preenchidos pelo mediador, exportar PDF e Excel genéricos, mudança de etapa para "em análise" e "enviado às seguradoras". Sem IA, sem subcontratante novo, sem dependências jurídicas além do parecer geral. Já poupa tempo (tudo num só sítio, ficha formatada, sem copiar de WhatsApp) e dá a linha de base cronometrada.
- **004b: extração com IA + análise antes de exportar.** Pré-preenche a ficha com a origem de cada campo e marca os "a confirmar"; a análise lista o que falta. Só arranca com a resposta jurídica sobre o envio de dados de saúde à Anthropic e com amostra de documentos reais para medir.
Porquê: a 004a entrega valor e é testável sem risco RGPD novo; a 004b tem a parte incerta (precisão, custo, jurídico) e beneficia de a 004a já gerar uma ficha manual que serve de "verdade" para medir a precisão da IA (campo IA vs. campo final do mediador). Um só pacote atrasaria tudo à espera do jurista.

**Versão mínima que prova valor:**
- 004a completa (acima), com ficha genérica e campos mínimos por tipo; arrancar pelos 3 tipos que o Henrique mais vende, não pelos 13.
- 004b mínima: só documentos digitais (PDF com texto) e CC; uma chamada por documento; campos devolvidos com origem (documento, página) e marca "a confirmar" abaixo de um limiar; sem modelo de recurso. Análise antes de exportar: lista de campos em falta e inconsistências simples (ex.: nome diferente entre documentos). Sugestões de valores, só como texto que o mediador aceita com um clique.

**Cortar ou adiar:**
- Templates por escritório e catálogo do admin (fase 2, já decidido).
- Modelo maior de recurso para digitalizações más (só se a medição mostrar necessidade; entretanto o mediador preenche à mão).
- OCR local no cliente (Tesseract/PaddleOCR no Flutter web é pesado e lento; ver custo abaixo).
- Extração em lote de todos os 13 tipos; reutilização automática de campos entre pedidos; comparação automática entre propostas.
- Painel de admin com custo de IA detalhado: basta uma tabela de uso por chamada (contagens, sem conteúdo) para o Henrique consultar.

**IA: fornecedor, custo e arquitetura (004b)**
- **Modelo:** Claude Haiku 5.5 (`claude-haiku-5-5`), como decidido; confirmar o id e o preço atuais na documentação da Anthropic quando a chave existir. Não pesquisei preços: o contexto já fixa a ordem de grandeza.
- **Custo por pedido (ordem de grandeza, não medido):** um pedido tem ~3 a 6 documentos, ~2 a 6 mil tokens de entrada cada e ~500 de saída. Isto dá frações de cêntimo a poucos cêntimos por pedido (0,001 a 0,05 USD, a gama do contexto é o extremo baixo e vale para texto, não para imagens). Imagens/PDFs digitalizados enviados como visão custam várias vezes mais por página. Mesmo no pior caso, o custo é irrelevante face ao tempo do mediador; o risco de custo é de volume por abuso, não de preço unitário. Mitigar com limite por pedido e por dia.
- **Onde corre:** edge function do Supabase (região UE), com a chave da API só como segredo do servidor, nunca na app. A função verifica que o utilizador é mediador com concessão ativa sobre o pedido, descarrega o ficheiro por URL assinada interna, chama a API, grava o resultado e regista uso (tokens, custo, sem conteúdo). O admin não vê o conteúdo (decisão de 25/11).
- **OCR vs. visão:** recomendo (A) texto de PDFs digitais extraído no servidor, sem OCR; para imagens e digitalizações, enviar a imagem ao modelo (visão) em vez de OCR local. Reduz peso na app e uma peça a manter, ao custo de enviar a imagem inteira ao subcontratante e de pagar mais por esses documentos. Medir na amostra real qual a proporção de digitalizações; se for baixa, nem compensa mais.
- **RGPD:** enviar documentos com dados de saúde e CC a um subcontratante nos EUA é o ponto mais sensível da feature. Condições a obter antes de ligar: DPA com a Anthropic assinado, cláusulas contratuais-tipo ou certificação EU-US DPF, retenção zero (ou a mais curta oferecida) e não uso para treino, e o texto de consentimento do cliente a referir expressamente o uso de IA (já na lista de entregas do jurista). Opção de reforço barata: não enviar à IA os documentos de saúde (questionários, relatórios) na versão mínima, só identificação, morada e apólices; a ficha de saúde fica manual. Nota: a região da API depende do que a Anthropic oferecer na altura; não está verificado.

**Dependências do Henrique:**
1. Chave da API Anthropic (conta e limite de gasto mensal definido, ex.: 20 EUR) como segredo da edge function. Só 004b.
2. Resposta do jurista às perguntas 8 e 10 de `docs/business/research/08-juridico.md` (transferência para a Anthropic, art. 22.º e AI Act) e o parecer geral antes de clientes reais. Bloqueia a 004b com dados reais.
3. Cronometrar 5 pedidos feitos à mão (linha de base) e fornecer 15 a 20 documentos reais ou anonimizados, de 3 tipos de seguro, para medir a extração.
4. Escolher os 3 tipos de seguro de arranque e confirmar os campos da ficha de cada um (referência: `docs/reference/tipos-de-seguro.md`).

**Riscos:**
- **Legal/confiança:** dados de saúde enviados a um terceiro fora da UE; cliente que não percebe que há IA. Mitigação: consentimento explícito, modo sem IA por pedido (o mediador pode não enviar à IA), parecer antes de dados reais.
- **Qualidade:** a IA troca um dígito num NIF ou apólice e o mediador não repara. Por isso "a IA só sugere": campo extraído fica "a confirmar" até o mediador o aceitar, a ficha mostra a origem, e não se exporta com campos obrigatórios por confirmar sem aviso.
- **Excesso de confiança (automation bias):** mostrar a origem do campo e o documento ao lado na revisão, não só o valor.
- **Medição enviesada:** com um só mediador (o Henrique) o resultado não generaliza; é isso que a fase B testa.
- **Custo de suporte:** ficheiros ilegíveis, PDFs protegidos, tipos de documento inesperados; prever sempre o caminho manual.
- **Escopo:** é a feature maior do roadmap; sem divisão arrisca arrastar meses.

**Decisões em aberto:**
1. Dividir a feature. A) 004a + 004b separadas (recomendado). B) uma só feature. C) só 004a e rever a IA depois da fase A.
2. Imagens e digitalizações. A) visão do modelo, sem OCR local (recomendado). B) OCR local no cliente como no contexto. C) só PDFs digitais na versão mínima, o resto manual.
3. Documentos de saúde na IA. A) fora da versão mínima, ficha de saúde manual (recomendado até haver parecer). B) incluir com retenção zero e DPA. C) incluir só depois do parecer.
4. Tipos de seguro de arranque. A) 3 tipos de maior volume do Henrique (recomendado). B) todos os 13. C) 1 tipo só, para medir mais depressa.

**Veredicto:** avançar mais pequeno. Aprovar 004a já (valor imediato, sem risco novo) e deixar a 004b condicionada à chave, à resposta jurídica e à amostra real; se a IA não chegar a 85% de campos certos em documentos digitais, mantém-se só a ficha manual, que já cumpre o objetivo de poupar tempo.
