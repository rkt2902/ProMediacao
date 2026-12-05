# Teste de porta falsa da 006: pedido de estimativa de seguro

Preparado a 2026-12-03 pelo bizdev. Aprovado pelo Henrique a 03/12 (ver `docs/decisions.md`, linha do gate 1 da 006). **Só se publica quando houver Cloudflare Pages.** Entradas: `01-business.md` (secções 3, 4 e 6), `02-spec.md` (campos A1 a A11 e M1 a M11), `docs/business/research/01-nome.md`.

## O que este teste prova e o que não prova

- **Prova:** se pessoas fora da carteira do Henrique pedem, por iniciativa própria, uma estimativa de Automóvel ou Habitação a um escritório que não conhecem bem, quando lhes aparece uma página com um formulário curto. É o sinal de **procura**, que é onde o `01-business.md` diz que a 006 mais provavelmente falha.
- **Não prova:** comparação entre escritórios (exige 3 escritórios na zona, fase B), semi-anonimização (aqui o cliente dá logo o contacto), nem que o resumo da 006 chega para uma oferta útil (isso mede-se na fase A, com o tempo por oferta).
- **Quem trata os dados é o escritório do Henrique** (mediador registado), como em qualquer pedido de contacto que receba. **A plataforma não participa**: nada vai para a app, nada passa pelo Supabase. Isto é deliberado: simplifica o RGPD e evita assumir o papel de responsável pelo tratamento antes do parecer.

## 1. Texto da página

Marcadores `[entre parênteses retos]` são para o Henrique preencher antes de publicar. **Não publicar com nenhum por preencher.**

### Cabeçalho (topo)

> **[Nome do escritório]** · mediador de seguros registado na ASF, n.º [número de registo ASF] · projeto ProDossier

Nota de marca: o nome ProDossier ainda não foi verificado no INPI nem no DNS.pt (ver `research/01-nome.md`, secção 4). Para não ficar preso ao nome, ele aparece só como "projeto ProDossier" no cabeçalho e no rodapé, nunca no título nem no domínio. Se o nome mudar, troca-se em dois sítios.

### Título

**Peça uma estimativa do seu seguro auto ou casa**

### Subtítulo

> Responda a algumas perguntas simples. Um mediador de seguros registado analisa o seu pedido e responde-lhe, pessoalmente, em até 2 dias úteis com uma estimativa.

### Como funciona (3 passos)

1. **Preenche o formulário** (cerca de 3 minutos). Escolha Automóvel ou Habitação e responda a perguntas de escolha simples. Não lhe pedimos matrícula, morada, NIF nem documentos.
2. **Um mediador do escritório analisa o pedido.** É uma pessoa, não um programa. Faz a estimativa com as seguradoras com que o escritório trabalha: [lista das seguradoras com que o escritório tem agência ou acordo]. Não comparamos todo o mercado.
3. **Recebe uma estimativa por email ou telefone, até 2 dias úteis.** É uma estimativa, não uma proposta. O valor final só é confirmado depois de falarmos consigo e de confirmarmos os dados completos. Só aí decide se quer avançar. Não tem qualquer compromisso.

### Quem somos (bloco curto, obrigatório)

> Este serviço é prestado pelo **[nome do escritório]**, [firma/NIF], com sede em [localidade]. Somos [agente / corretor / agente vinculado à seguradora X: escolher o que é verdade] de seguros registado na ASF com o n.º [número], que pode confirmar em [ligação para o registo da ASF]. [Receitas: "Recebemos uma comissão da seguradora se contratar através de nós. Pedir uma estimativa não tem custo para si."] **Henrique confirma que a frase corresponde à realidade antes de publicar.**

### O que acontece aos seus dados

- Usamos o que escrever **só para responder a este pedido**. Não os vendemos nem os usamos para publicidade de terceiros.
- Quem os recebe: o mediador do escritório e o serviço que aloja este formulário ([Tally ou Forminit], que trata os dados em nosso nome, com alojamento na UE).
- Não lhe pedimos dados de saúde, matrícula, morada nem NIF neste formulário. Se avançar, pediremos o que for necessário num segundo passo, e dir-lhe-emos para quê.
- Se não houver seguimento, **apagamos o seu pedido ao fim de 30 dias**. Se se tornar nosso cliente, passa a ser tratado como qualquer cliente do escritório.
- Pode pedir o acesso, a correção ou o apagamento em qualquer altura, para [email do escritório]. Detalhes na [Política de Privacidade].

### Formulário

Ver secção 2.

### Mensagem depois de enviar

> **Pedido recebido. Obrigado.**
>
> Um mediador do **[nome do escritório]** vai analisar o seu pedido e contactá-lo por [o meio que escolheu] **até [data = 2 dias úteis a partir de hoje, ou "2 dias úteis"]**. Vai receber uma estimativa indicativa, não uma proposta: o valor final só se confirma depois de falarmos consigo e de confirmarmos os dados completos.
>
> Se não tiver notícias nossas até lá, escreva-nos para [email]. Para apagar o seu pedido, escreva para o mesmo endereço.

Notas de redação:

- Não usar "comparar", "melhor preço", "o mais barato", "orçamento" nem "proposta" na página. Usar **"estimativa"** e **"indicativa"**.
- Não escrever "plataforma", "app", "portal" nem "em breve". A página descreve um serviço manual que existe hoje.
- Não prometer um prazo que o Henrique não consegue cumprir. Se os 2 dias úteis forem apertados, passar a 3.

## 2. Formulário

Princípio: **só as escolhas da lista fechada da spec (A1 a A11, M1 a M11), mais o contacto**, e duas perguntas de medição (é cliente? como soube?). **Sem caixa de texto livre** (nem "observações"): evita receber por engano dados de saúde ou de terceiros, e dá o mesmo teste que a 006 vai ter.

### Início

1. **O que quer segurar?** Automóvel · Habitação (escolha obrigatória; determina o resto)

### Automóvel (spec A1 a A11)

| # | Pergunta | Opções |
| --- | --- | --- |
| A1 | Distrito do risco | 18 distritos, R.A. Açores, R.A. Madeira |
| A2 | A sua idade | 18-24, 25-29, 30-39, 40-49, 50-59, 60-69, 70 ou mais |
| A3 | Há quantos anos tem carta? | menos de 2, 2 a 4, 5 a 9, 10 ou mais |
| A4 | Tipo de veículo | citadino, familiar, SUV, comercial ligeiro (a lista de marcas e modelos comuns da spec ainda não existe: na porta falsa fica só o segmento) |
| A5 | Ano da matrícula | antes de 2005, 2005-2006, 2007-2008, 2009-2010, 2011-2012, 2013-2014, 2015-2016, 2017-2018, 2019-2020, 2021-2022, 2023-2024, 2025-2026 |
| A6 | Combustível | gasolina, gasóleo, híbrido, elétrico |
| A7 | Uso | particular, profissional |
| A8 | Tem garagem? | sim, não |
| A9 | Sinistros nos últimos 3 anos | 0, 1, 2 ou mais |
| A10 | Cobertura pretendida | responsabilidade civil; com danos próprios (com franquia); todos os riscos |
| A11 | Mês de renovação (opcional) | janeiro a dezembro, ou "não indicado" |

### Habitação (spec M1 a M11)

| # | Pergunta | Opções |
| --- | --- | --- |
| M1 | Distrito do imóvel | como A1 |
| M2 | Zona | urbana, rural |
| M3 | Tipo de imóvel | apartamento, moradia isolada, moradia geminada ou em banda |
| M4 | Área | até 25, 26-50, 51-75, ... em faixas de 25 m² até 300; "mais de 300 m²" |
| M5 | Ano de construção | antes de 1950, 1950-1959, 1960-1969, ... 2010-2019, 2020 ou depois |
| M6 | Regime | proprietário, arrendatário |
| M7 | Capital do edifício (só se for proprietário) | faixas de 25.000 € até 500.000 €; "mais de 500.000 €"; "não sei" |
| M8 | Capital do recheio | faixas de 5.000 € até 100.000 €; "mais de 100.000 €"; "não sei" |
| M9 | Obras de canalização ou eletricidade | nos últimos 30 anos, há mais de 30 anos, não sei |
| M10 | Alarme ou segurança | sim, não |
| M11 | A sua idade | como A2 |

Diferenças face à spec, todas de propósito para o teste:

- Acrescentei "não sei" em M7 e M8, porque um cliente real sem esse valor desiste do formulário. Mede-se quantos o usam; se for muitos, a 006 tem de ajudar o cliente a estimar capitais (informação útil).
- O generalizador do servidor (modelo para segmento, "moradia isolada" para "moradia" em distritos de baixa densidade) **não existe aqui**: o Henrique vê o que o cliente escolheu. Não é problema, porque o cliente dá o contacto.
- Ordem como na spec, tudo obrigatório exceto A11.

### Contacto

| Campo | Regra |
| --- | --- |
| Primeiro nome (ou nome completo) | obrigatório |
| Email | obrigatório (confirma a receção, e é o canal por defeito) |
| Telemóvel | opcional; preencher se preferir que liguem |
| Como prefere ser contactado? | email, telefone, tanto faz |
| Tem 18 anos ou mais? | caixa obrigatória |

### Perguntas de medição (não pedem nada pessoal)

| Pergunta | Opções | Para quê |
| --- | --- | --- |
| Já é cliente do [nome do escritório]? | sim, não, prefiro não dizer | métrica "envios de não-clientes" |
| Como encontrou esta página? | por um amigo ou familiar, por um cliente do escritório, grupo ou rede social local, outro | canal de tráfego (complementa o parâmetro do link, ver secção 4) |

Nota: o campo oculto `origem` (preenchido pelo link) diz o canal real; a pergunta "como encontrou" só serve como verificação. A "pergunta já é cliente" é autodeclarada: o Henrique confirma ao responder (e só conta como não-cliente se não estiver na carteira).

### Consentimento (texto curto, caixa não pré-marcada, obrigatória)

> Li a [Política de Privacidade] e autorizo o **[nome do escritório]** a tratar os dados que indiquei neste formulário **para me responder a este pedido de estimativa**. Posso retirar esta autorização em qualquer altura, escrevendo para [email].

**Política de privacidade (conteúdo pendente do jurista).** Ligação no formulário e no rodapé. Até haver texto aprovado pelo jurista, **a página não se publica**. Para o jurista e para o Henrique, o texto tem de cobrir pelo menos:

- identidade e contactos do responsável (o escritório, não a plataforma);
- finalidades (responder ao pedido e, se avançar, a relação de mediação), base legal (a confirmar: diligências pré-contratuais a pedido do titular e/ou consentimento), destinatários (o serviço de formulário como subcontratante, com DPA assinado), alojamento UE;
- prazo de conservação (30 dias sem seguimento), direitos do titular e direito de queixa à CNPD;
- se há transferências fora da UE (ver riscos na secção 5);
- informação de mediador exigida pelas regras de distribuição de seguros no primeiro contacto (a confirmar com o jurista).

Estado: **pendente do jurista**. Entretanto, o Henrique pode usar o modelo de política que o escritório já tem para o site ou pedidos de contacto, se existir, desde que o jurista a confirme para esta finalidade.

## 3. Como montar sem código da app

Duas peças: (a) uma página estática no Cloudflare Pages, (b) um formulário com dados na UE. Os dois serviços ficam desligados da app e do Supabase.

### Opções para o formulário

| | **A. Tally (formulário embutido)** | **B. Forminit (formulário HTML próprio)** |
| --- | --- | --- |
| Como funciona | Cria-se o formulário no site da Tally e cola-se um fragmento (`<iframe>`) na página | O formulário é HTML da própria página, e os envios vão para o endereço do Forminit |
| Dados na UE | A Tally anuncia "EU-based data storage and processing", feito e alojado na UE, com DPA disponível. (Afirmação da própria Tally; ver fontes) | O Forminit diz que guarda os dados na AWS na Irlanda, com DPA. (Afirmação do próprio fornecedor, em artigo seu; ver fontes) |
| Esforço | Baixo. Sem escrever HTML do formulário | Médio. Há que colar o HTML dos campos (incluindo a lógica Automóvel/Habitação, que exige um pouco de JavaScript) |
| Perguntas condicionais (Automóvel ou Habitação, M7 só para proprietário) | Sim, no editor (confirmar que o plano gratuito as inclui; se não incluir, usar duas páginas do formulário) | Têm de ser escritas à mão em HTML e JavaScript |
| Texto do consentimento e design | Aceitável, mas dentro da moldura da Tally | Total controlo |
| Campo oculto `origem` a partir do link | Sim (campos ocultos lidos do endereço) | Faz-se com um pouco de JavaScript |
| Custo | Plano gratuito (confirmar o que inclui antes de publicar) | Confirmar o plano gratuito e os limites antes de escolher |
| Principal risco | Alguns subcontratantes da Tally podem estar fora da UE: ler o DPA e a lista de subcontratantes | A alegação "Irlanda" vem do próprio fornecedor e não a confirmei no DPA; mais código a manter |
| O Henrique faz sozinho? | **Sim** | Só com ajuda para o JavaScript |

Excluídos: **Formspree** (fontes concorrentes dizem que guarda só nos EUA, sem opção UE; não confirmado, por isso fica de fora), **Web3Forms** e **Basin** (a mesma fonte indica EUA ou Canadá), e qualquer serviço de formulários sem DPA. **Google Forms** só se não houver alternativa, porque os dados ficam sob a conta Google do escritório e a localização não é controlada pela via normal (não pesquisei).

### Recomendação: **A, Tally**

Porque o Henrique faz tudo sozinho, sem código, e a lógica condicional do formulário (a parte mais trabalhosa) já vem pronta. A opção B só compensa se o Henrique quiser controlo total do aspeto e do texto; no teste, isso não é o que está em causa. **Antes de publicar**, o Henrique deve: (1) abrir o DPA e a lista de subcontratantes da Tally e confirmar que o alojamento dos envios é na UE; (2) enviar um pedido de teste e verificar que a notificação por email chega; (3) confirmar o que o plano gratuito inclui (lógica condicional, campos ocultos, notificações). Se algum falhar, passar à B.

### Passos (Tally + Cloudflare Pages)

**Passo 1. Formulário na Tally**

1. Criar conta em tally.so com o email do escritório. Escolher a região UE se for oferecido, e ler o DPA e a lista de subcontratantes.
2. Criar um formulário novo. Primeira pergunta: "O que quer segurar?" (Automóvel ou Habitação).
3. Acrescentar as perguntas da secção 2. Usar a lógica condicional para mostrar o bloco Automóvel ou o bloco Habitação conforme a primeira resposta. Tornar obrigatório tudo exceto A11. Tornar M7 visível só se M6 for "proprietário".
4. Acrescentar o contacto e as duas perguntas de medição. No consentimento, usar uma caixa de seleção obrigatória com o texto da secção 2, com o link para a política.
5. Acrescentar um **campo oculto** chamado `origem` (a Tally lê-o do endereço, por exemplo `?origem=rede`).
6. Definir a mensagem de agradecimento com o texto da secção 1.
7. Ativar a notificação por email para o endereço do escritório (cada envio avisa o Henrique).
8. Desativar tudo o que seja de marketing: sem partilha de dados, sem lista de email, sem integração de terceiros.
9. Enviar 2 pedidos de teste (um Automóvel, um Habitação), confirmar que chegam por email e que a mensagem final aparece. **Apagar os testes** na Tally.

**Passo 2. Página estática**

1. Criar no computador uma pasta `porta-falsa` com um ficheiro `index.html` com o texto da secção 1 e o formulário embutido (modelo mínimo abaixo) e uma segunda página `privacidade.html` com a política aprovada.
2. Testar abrindo o `index.html` no navegador, em telemóvel e computador.

**Passo 3. Cloudflare Pages**

1. Criar conta no Cloudflare (gratuita) e abrir **Workers e Pages > Criar > Pages > Carregar ativos** (Direct Upload).
2. Dar um nome ao projeto, arrastar a pasta `porta-falsa` e implementar. O endereço fica `nome-do-projeto.pages.dev`.
3. Se tiver um domínio, ligar em **Domínios personalizados**. Não é necessário para o teste; o `.pages.dev` serve.
4. Ativar o **Web Analytics** do Cloudflare para a página (mede visitas sem cookies, a confirmar na conta; se pedir cookies, o aviso de cookies passa a ser necessário). Ver o painel de métricas em **Analytics**.
5. Fazer ver ao jurista a página publicada **antes** de a divulgar. Corrigir o que ele indicar e voltar a carregar a pasta (nova implementação, 1 minuto).

**Modelo mínimo de `index.html`** (só estrutura; o texto vem da secção 1; o `src` do iframe é o endereço de incorporação que a Tally dá no botão "Partilhar > Incorporar"):

```html
<!doctype html>
<html lang="pt-PT">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Peça uma estimativa do seu seguro auto ou casa | [Nome do escritório]</title>
  <meta name="robots" content="noindex">
</head>
<body>
  <header>[Nome do escritório] · mediador de seguros registado na ASF, n.º [número] · projeto ProDossier</header>
  <main>
    <h1>Peça uma estimativa do seu seguro auto ou casa</h1>
    <p>[Subtítulo]</p>
    <h2>Como funciona</h2>
    <ol><li>[Passo 1]</li><li>[Passo 2]</li><li>[Passo 3]</li></ol>
    <h2>Quem somos</h2><p>[Bloco quem somos]</p>
    <h2>O que acontece aos seus dados</h2><ul><li>[Pontos]</li></ul>
    <iframe src="[ENDEREÇO DE INCORPORAÇÃO DA TALLY]" title="Formulário" width="100%" height="900" frameborder="0"></iframe>
  </main>
  <footer><a href="privacidade.html">Política de Privacidade</a> · [email] · projeto ProDossier</footer>
</body>
</html>
```

`noindex` mantém a página fora do Google: o tráfego vem só dos links que o Henrique partilha, o que também limita pedidos fora da zona e spam.

O `iframe` da Tally não passa o parâmetro `origem` por si só: no endereço do iframe tem de se acrescentar o parâmetro oculto, ou então, mais simples, **usar um endereço da página por canal** (`?origem=rede`) e fazer o formulário abrir em ligação direta quando for preciso. Se isto for complicado, dispensar o campo oculto e medir o canal só pela pergunta "Como encontrou esta página?" (menos fiável, suficiente para 30 dias).

## 4. Como levar tráfego (sem custo) e o que medir

### Canais (por ordem de esforço)

1. **Rede pessoal do Henrique** (família, amigos, antigos colegas, WhatsApp e redes sociais pessoais): uma mensagem curta com a ligação. Pedir-lhes que reencaminhem a quem tenha seguro auto ou casa a renovar.
2. **Clientes atuais a indicar:** ao atender um cliente, dizer "se conhecer alguém que queira uma estimativa, mande esta ligação". O cliente indicado não é "não-cliente" por ter sido o cliente a enviar, mas sim por ser **outra pessoa**. O que importa é que o **autor do pedido** não seja cliente.
3. **Grupos locais** (Facebook, WhatsApp, associações de bairro ou de moradores, grupos de condomínios, comércio local): publicar **apenas onde as regras do grupo o permitirem**, com a oferta de forma clara e honesta, sem spam.
4. **Rodapé de email e assinatura** do escritório, e um cartaz com QR (impresso, sem custo se o Henrique tiver impressora).

Cada canal tem uma ligação própria (`...?origem=rede`, `...?origem=clientes`, `...?origem=grupos`, `...?origem=outro`), para saber o que funciona.

Fora do teste: anúncios pagos, SEO, comparar com sites de comparação. O `01-business.md` diz que a aquisição paga só entra depois de medir o canal do Henrique.

### Métricas a registar

Uma folha simples (Excel ou Google Sheets), uma linha por semana, **sem dados pessoais**:

| Métrica | Onde obter |
| --- | --- |
| Visitas à página (por canal, se possível) | Cloudflare Web Analytics |
| Envios do formulário (total, por tipo Automóvel/Habitação, por canal) | painel da Tally |
| Envios de **não-clientes** (autodeclarados e confirmados pelo Henrique ao responder) | contagem manual ao tratar cada pedido |
| Tempo de resposta: do envio à primeira resposta ao cliente | hora da notificação na Tally contra hora do contacto; registar o tempo em horas úteis |
| Envios a que respondeu dentro de 2 dias úteis | idem |
| Estimativas dadas e pessoas que quiseram avançar (quantas) | contagem manual |
| Respostas "não sei" em M7/M8 (contagem) | painel da Tally |

### Critério de sucesso a 30 dias

Coerente com o `01-business.md` (secção 6): fase A pede **15 pedidos de não-clientes em 60 dias** (cerca de 8 em 30) e manda **parar a aquisição abaixo de 6 em 60 dias** (cerca de 3 em 30). A porta falsa usa a mesma escala, a 30 dias:

| Resultado a 30 dias (envios completos de **não-clientes**) | Leitura | Decisão |
| --- | --- | --- |
| **8 ou mais** | Há procura com o canal do Henrique | Avançar com a 006 como está; escolher o canal de tráfego antes da fase B |
| **3 a 7** | Procura fraca ou canal fraco | Prolongar 30 dias com um canal novo (grupos, QR) e rever o texto antes de concluir |
| **menos de 3** | Sem sinal com o canal do Henrique | Não investir em aquisição; a 006 fica parada à espera de tráfego (critério do `01-business.md`) |

Sinais de apoio (não bloqueiam a decisão): **taxa visita para envio** (a minha estimativa de referência é cerca de 5%, sem base; ajusta-se quando houver dados), percentagem de envios em que o Henrique responde em 2 dias úteis (a fase A pede 60%), percentagem de quem quer avançar depois da estimativa (a fase A pede 30%).

**Cuidado ao ler os números:** tráfego vindo da rede pessoal e de clientes indicados sobrestima a procura de estranhos. Um bom resultado prova que a rede do Henrique funciona; só prova procura geral se vierem envios de grupos locais ou de pessoas que o Henrique não conhece. Registar à parte os envios de pessoas que ele não conhece.

## 5. Riscos e o que fazer com os pedidos

### Riscos

**RGPD**

- **Política de privacidade sem texto aprovado:** a página não se publica sem ele (pendente do jurista).
- **Subcontratante fora da UE:** dependemos da afirmação do fornecedor. Ler o DPA e a lista de subcontratantes, guardar uma cópia, e ter pronto o plano B (Forminit ou, no limite, um formulário só por email do escritório).
- **Dados em excesso:** o formulário não tem texto livre, matrícula, morada, NIF nem saúde. Não o alterar para acrescentar mais campos durante o teste. A 18+ evita dados de menores.
- **Conservação:** apagar no formulário e no email os pedidos sem seguimento ao fim de 30 dias. Marcar uma tarefa no calendário. Os dados do formulário **não vão para a app** (o parecer ainda não existe); os clientes que avancem entram nos sistemas habituais do escritório.
- **Pedido de apagamento ou acesso:** responder pelo email do escritório em prazo curto (a lei dá 1 mês).
- **Responsável pelo tratamento:** é o escritório do Henrique. O Henrique deve confirmar com o jurista se isto precisa de registo no mapa de tratamentos do escritório.

**ASF e mediação**

- **Parecer de comparador:** a página fala de **uma estimativa** feita pelo escritório com as **suas** seguradoras, sem "comparar" nem "melhor preço". Não ordenar nem classificar seguradoras na resposta.
- **Informação obrigatória do mediador** (identificação, n.º de registo, tipo de mediador, seguradoras, remuneração): o bloco "Quem somos" cobre isso, mas o jurista deve confirmar se falta algum elemento no primeiro contacto.
- **Tipo de mediador:** se o escritório for agente vinculado a uma seguradora, só pode estimar essa. O texto tem de dizer o que é verdade.
- **Aconselhamento:** a estimativa não é aconselhamento. O aconselhamento (análise de necessidades) faz-se depois, com dados completos, como em qualquer pedido normal.

**Expectativa do cliente**

- **Confundir estimativa com preço final:** a página, a mensagem de confirmação e a resposta dizem "indicativa". Na resposta, mostrar sempre um intervalo (como na 006: máximo até 1,35 vezes o mínimo) e explicar o que pode mudar o valor.
- **Prometer plataforma:** a página não diz "plataforma", "app" nem "em breve".
- **Prazo:** responder dentro de 2 dias úteis. Se não conseguir, escrever ao cliente antes de passar o prazo. Um pedido sem resposta custa mais confiança do que não ter página.
- **Cliente que espera comparar vários escritórios:** não aqui. Dizer na resposta que é só este escritório.
- **Spam e pedidos falsos:** `noindex` e o tráfego controlado reduzem; se aparecerem, apagar. Se o volume subir, ativar o anti-spam da Tally.
- **Reputação do nome ProDossier:** marca por verificar. Usar só como "projeto".

### O que fazer com cada pedido recebido

1. **Ao receber a notificação:** abrir o pedido, registar a hora e a origem na folha de medição (sem dados pessoais).
2. **Resposta em 2 dias úteis**, pelo canal escolhido. Dizer quem é, o n.º ASF e que é uma **estimativa indicativa**; indicar o intervalo (não um valor único) e as seguradoras consideradas. Se faltarem dados para o cálculo, pedir os mínimos (por exemplo, a idade exata ou os capitais), explicando para quê.
3. **Cronometrar** o tempo gasto na estimativa (alimenta a métrica da fase A: inferior a 15 minutos por oferta).
4. **Se o cliente quiser avançar:** passar ao processo normal do escritório (pedir documentos, aconselhamento, proposta), com o novo consentimento e informação habituais. Perguntar se prefere o pedido de documentos por email ou, se a app já existir, por ela (mas nunca importar dados do formulário para a app antes do parecer).
5. **Se não quiser avançar ou não responder:** fechar o pedido, anotar o motivo (preço acima do esperado, já tinha seguro, sem resposta) numa coluna da folha (sem identificar a pessoa) e apagar o pedido ao fim de 30 dias.
6. **Nunca:** usar os contactos para marketing, adicioná-los a listas, partilhá-los, ou contactar o cliente por um canal que ele não indicou.
7. **No fim dos 30 dias:** apurar as métricas e preencher a decisão na tabela da secção 4. Registar o resultado em `docs/decisions.md` (o lead faz isso).

## Antes de publicar: lista de verificação do Henrique

1. Cloudflare Pages ativo (condição para publicar).
2. Texto da política de privacidade aprovado pelo jurista (pendente).
3. DPA e subcontratantes da Tally lidos, com alojamento UE confirmado, ou plano B escolhido.
4. Todos os `[marcadores]` preenchidos (nome do escritório, n.º ASF, tipo de mediador, seguradoras, remuneração, email).
5. Teste de ponta a ponta feito e os testes apagados.
6. Jurista viu a página publicada e as respostas-tipo.
7. Folha de métricas criada e lembrete de apagar ao fim de 30 dias.

## Fontes

- Tally, página sobre formulários conformes com o RGPD (alojamento e processamento na UE, DPA disponível): <https://tally.so/help/best-gdpr-form-builders>. É a afirmação da própria Tally; não confirmei o DPA nem a lista de subcontratantes.
- Forminit, comparação de serviços de formulário (Forminit na AWS Irlanda com DPA; Web3Forms nos EUA; Basin no Canadá ou EUA; Formspree sem opção UE segundo fontes concorrentes): <https://forminit.com/blog/best-form-backend-services-2026/>. Artigo do próprio fornecedor, por isso parcial; as alegações sobre a Formspree e os outros são de um concorrente e não foram verificadas nos documentos de cada um.
- Os valores 8 e 3 em 30 dias derivam dos limiares a 60 dias do `01-business.md` (15 e 6); a taxa de cerca de 5% de visita para envio é estimativa minha, sem medição.
