# 01 Negócio: 005 Pedidos iniciados pelo cliente

Avaliação a 2026-12-02. Sem pesquisa web: nada do que decide aqui depende de mercado externo.

## O que já existe (lido no código)

- `requests.origin` aceita `'cliente'` e `request_recipients` permite vários escritórios por pedido (002, preparado de propósito). `proposals` já existe como tabela.
- O cliente já tem lista de pedidos e ecrã do pedido (`lib/features/client_requests/presentation/my_requests_page.dart` e `client_request_page.dart`, da 003). Ou seja, o "ecrã por pedido" não é novo: só falta mostrar "a quem foi enviado" e, mais tarde, as propostas.
- Não existe: criar pedido do lado do cliente, registo sem convite (desativado no Auth desde 26/11, decisão deliberada), escolher escritório, diretório.
- Decisões de partida: partilha do cliente para o escritório, tudo ou nada, com retirada (25/11); autorregisto adiado para esta feature (gate 1 da 001, 26/11); piloto fase A (uso interno, só depois do parecer jurídico) e fase B (3 a 5 mediadores) com critérios de passagem registados a 26/11.

## Objetivo de negócio

Provar o diferenciador da plataforma: o cliente é dono dos dados e pede a mais do que um escritório sem reenviar tudo. Isto só tem valor quando há **mais do que um escritório** na plataforma. Na fase A há um (o do Henrique), por isso o valor "pedir a vários" é zero hoje. O valor que existe na fase A é mais pequeno: o cliente que já é do escritório pede um novo seguro sozinho, sem esperar que o mediador crie o pedido.

## 1. Vale a pena fazer a 005 agora?

**Não na forma do roadmap.** A 005 completa (registo aberto + vários escritórios) não prova nada na fase A, depende do parecer jurídico (partilha com vários escritórios, dados de saúde, pergunta 11 do briefing) e abre superfície de abuso e suporte antes de haver um único cliente real. É a feature com pior relação custo/prova da lista neste momento.

**O que faz sentido agora é uma 005 mínima (005a):** o cliente já existente pede um seguro a **um escritório com quem já tem acesso** (o que o convidou). Aproveita o modelo da 002 e o ecrã da 003, não precisa de diretório, nem de registo aberto, nem de consentimento novo (já existe `consent_grants` para esse escritório). Prova uma coisa que o Henrique consegue medir na fase A: os clientes recorrentes pedem sozinhos o 2.º e 3.º seguro, e o mediador poupa o passo de os criar.

**Alternativa ainda mais barata** (se o Henrique quiser esperar para ver se há procura): um botão "Pedir outro seguro" no ecrã do cliente que abre um pedido de contacto/lista de tipos e cria o pedido do lado do escritório já existente com `origin = 'cliente'`. É exatamente a 005a. Mais barata que isto só é o cliente enviar WhatsApp ao mediador, que é o que se quer substituir.

Recomendação: fazer a 005a depois do gate 4 da 004a e do parecer jurídico para clientes reais; adiar o resto (005b) para a fase B, ao lado da 006 e da 007.

## Versão mínima que prova valor (005a)

Entra:
- Cliente com conta e acesso concedido a um escritório cria pedido: escolhe um ou vários tipos de seguro, nota opcional, vai para esse escritório (`origin = 'cliente'`, um destinatário).
- Mediador vê o pedido com a etiqueta "Pedido pelo cliente" (o protótipo já a tem) e notificação existente.
- Ecrã por pedido do cliente: acrescentar "a quem foi enviado" (hoje só um escritório) e o estado em 4 etapas.
- Limite por cliente (por exemplo 5 pedidos abertos por dia) para evitar spam acidental.

Corta ou adiar (005b, fase B):
- Registo sem convite. Abre a plataforma a contas anónimas, spam e a obrigação de verificar quem é o cliente antes de haver sequer parecer. Mantém-se desativado.
- Escolher vários escritórios. Exige haver vários e um modo de os encontrar.
- Propostas (006) e anúncio/diretório (007).

## 2. Como o cliente encontra um escritório sem diretório (para a 005b)

Não encontra: **o escritório traz o cliente**. Proposta: cada escritório tem um link/código próprio ("ligação do escritório") que o mediador partilha por email, WhatsApp ou cartão. O cliente que abre o link regista-se (link mágico por email, já existente) e fica a pedir apenas àquele escritório, com o consentimento desse escritório. Para pedir a um segundo escritório, o cliente cola o segundo link/código. Vantagens: sem lista pública de escritórios (que é uma questão de privacidade e de produto, como a 001 já assinalou), cada mediador controla de onde vêm os clientes, e o crescimento é feito pelos mediadores, que é o canal real. O diretório (007) só vem depois, com parecer jurídico.

Limitação honesta: o cliente "que escolhe escritórios" passa a ser "cliente que recebeu dois links". É menos mágico do que o roadmap, mas é o que se consegue sem diretório nem jurista.

## 3. Riscos

- **RGPD.** Pedir a vários escritórios é o centro do diferenciador e a pergunta jurídica mais sensível: consentimento por escritório, dados de saúde, quem é responsável pelo tratamento, e a retirada com os deveres de conservação (perguntas 1, 2, 5 do briefing). O texto de consentimento por escritório tem de ser claro e dado **antes** do pedido sair, com o nome do escritório. Na 005a o risco é baixo (consentimento já dado a esse escritório). Na 005b não avançar sem parecer.
- **Abuso.** Registo aberto convida a contas falsas e a pedidos em massa que gastam tempo dos mediadores. Mitigação mínima na 005b: confirmação de email, limite por cliente e por escritório, e o escritório pode bloquear/recusar. Só registo por link do escritório já reduz muito o risco. Hoje o registo público está desligado e deve ficar assim até lá.
- **Confiança dos mediadores.** Já decidido que um escritório não vê os outros destinatários. Mas o mediador sabe que o cliente pode pedir a outros e isso pode pô-lo na defensiva (concorrência, cliente "de comparação"). Dizer-lhe de forma explícita na onboarding da fase B: sem cobrança por lead e sem partilha de dados entre escritórios. Teste: perguntar aos 3 a 5 mediadores da fase B se aceitariam este modelo antes de construir a 005b.
- **Custo de suporte.** Cada pedido do cliente cria trabalho de resposta para o mediador. Se os pedidos chegam sem triagem (pedido frio de alguém que não conhece o escritório), o mediador perde tempo e culpa a plataforma. Na 005a não há pedidos frios; na 005b sim, e é o principal risco de suporte. O admin não vê dados, por isso não consegue ajudar em casos concretos sem o cliente ou o mediador.
- **Dependências em aberto:** SMTP/domínio (o link mágico a clientes novos precisa de email real), parecer jurídico, escolha dos mediadores da fase B.

## 4. Métrica de sucesso

005a, medida na fase A (clientes do escritório do Henrique), a 60 dias depois de ter clientes reais:
- Pelo menos **30%** dos pedidos novos de clientes que já têm um pedido anterior nascem do lado do cliente (`origin = 'cliente'`), e
- pelo menos **3 pedidos** iniciados por clientes diferentes, sem o Henrique os pedir por outro meio, e
- tempo médio de criação do pedido pelo mediador (a poupar) medido, sem aumento de chamadas/mensagens de dúvida.

Se ficar abaixo de 3 pedidos em 60 dias, a recomendação é não construir a 005b e rever a premissa de que o cliente quer iniciar pedidos.

005b (fase B): pelo menos **2 de 3 a 5 mediadores** dizem que aceitariam clientes vindos do link de outro escritório e **20%** dos clientes com mais de um link usam-no para pedir a segundo escritório em 90 dias. Sem isto, a 007 não se justifica.

## Decisões que o Henrique tem de tomar

**D1. Quando e com que âmbito fazer a 005.**
- A) Fazer a 005 completa agora (registo aberto, vários escritórios).
- B) **Recomendado:** fazer só a 005a (cliente existente pede a um escritório que já tem acesso) logo após a 004a e o parecer jurídico; 005b na fase B.
- C) Adiar a 005 toda para a fase B e deixar os pedidos só do mediador na fase A.
Razão: B dá medição real do comportamento do cliente com custo pequeno e não depende de ter outros escritórios. A só faz sentido com vários escritórios. C é válido se o Henrique preferir concentrar-se em medir o tempo poupado.

**D2. Como o cliente chega a um escritório na 005b.**
- A) **Recomendado:** link/código por escritório, partilhado pelo mediador; sem diretório.
- B) Diretório público de escritórios (é a 007).
- C) Pesquisa por nome do escritório (mostra o diretório de forma indireta).
Razão: A mantém a privacidade e o crescimento nas mãos dos mediadores, e não precisa do parecer sobre o anúncio aberto.

**D3. Registo sem convite.**
- A) **Recomendado:** manter desativado até à fase B e abrir só por link do escritório, com confirmação de email e limites.
- B) Abrir registo público geral na 005.
- C) Nunca abrir: o cliente só entra por convite do escritório (e a 005b é só "pedir a outro escritório com convite dele").
Razão: B traz spam e suporte sem benefício antes de haver vários escritórios. C é a alternativa mais segura se o parecer for restritivo.

**D4. Os mediadores devem poder ver que o cliente pediu a outros escritórios?**
- A) **Recomendado:** não, nunca (já decidido a 25/11); dizê-lo claramente aos mediadores na fase B.
- B) Mostrar só o número ("pedido também enviado a outros escritórios").
- C) Deixar o cliente escolher se quer mostrar.
Razão: A protege o cliente e é coerente com o modelo; B pode ajudar o mediador a decidir quanto esforço dedicar mas arrisca o cliente a pressões. Reavaliar se os mediadores o pedirem na fase B.

## Veredicto

**Avançar mais pequeno:** só a 005a (cliente existente cria pedido para o escritório com que já tem acesso), depois da 004a fechada e do parecer jurídico. O registo sem convite, a escolha de vários escritórios e o diretório ficam para a fase B (005b e 007), com a ligação do escritório como forma de encontrar escritórios. A 005 do roadmap, tal como está escrita, não prova valor na fase A.
