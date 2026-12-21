# 01 Negócio: 008 Os meus seguros (área do cliente)

## Ponto de partida (o que o cliente já tem hoje)

- "Os meus pedidos" (005a): lista de pedidos, ecrã por pedido, ecrã por grupo (um tipo a 2 ou mais escritórios), arquivo de documentos e escritórios com acesso.
- Pedido público (006): resumo, ofertas indicativas lado a lado, escolha e prémio confirmado.
- Não existe nenhum conceito de "seguro" ou "apólice" do cliente. Verifiquei `lib/` e as migrações: não há seguradora, data de renovação nem prémio guardados como dados do cliente. O que há é pedidos, ofertas (com "válida até") e documentos.

Conclusão honesta: o roadmap diz "Os meus seguros, por seguro; dentro, os pedidos e as propostas recebidas lado a lado". Se "por seguro" for só agrupar por tipo, é um reagrupamento do que a 005a e a 006 já mostram. Ofertas já aparecem lado a lado no ecrã do pedido público. Isso não justifica uma feature: seria um redesenho sem sinal de valor. O que falta (e o protótipo e o backlog de 25/11 já pediam) são **os seguros que o cliente já tem**: seguradora, renovação, prémio.

## Objetivo de negócio

Dar ao cliente um motivo para voltar à app **sem ter um pedido em curso**. Hoje o uso é episódico (um pedido e acabou). A data de renovação é o único gancho natural de retorno no negócio de seguros: é quando o cliente compara e muda, e é quando o mediador ganha ou perde a carteira. Isto serve os dois lados: cliente (não deixa renovar às cegas) e escritório (pedido novo chega com 30 a 60 dias de antecedência, não na véspera).

Sem comissão nem venda direta (decisão de receita): o valor para o escritório é reter e trazer pedidos, não monetizar o cliente.

## Métrica de sucesso

Ainda não há clientes reais (uso interno só depois do parecer; piloto fase B com 3 a 5 mediadores). Por isso as metas são para o piloto, com amostras pequenas, e lidas como sinal e não como prova:
- **Ativação:** 40% ou mais dos clientes do piloto registam pelo menos 1 seguro com data de renovação nas 2 primeiras semanas.
- **Retorno:** pelo menos 1 em cada 5 lembretes de renovação leva a abrir a app em 7 dias; pelo menos 1 em 10 termina num pedido novo (a mesma ou outro escritório) até à data.
- Se a ativação ficar abaixo de 20%, o cliente não vê valor em declarar os seus seguros e a feature morre ou volta a ser só vista por tipo.

## Opções (recorte)

- **A. Só vista por tipo.** Agrupar pedidos e ofertas por tipo de seguro. Zero dados novos, esforço baixo (cerca de 2 em 5), mas sobrepõe 005a e 006 e não traz retorno. Valor 1 em 5. Não recomendo.
- **B. Seguros declarados + renovação (recomendado).** O cliente tem uma lista "Os meus seguros" com os que já tem: tipo, seguradora, data de renovação, prémio opcional. Entrada à mão (3 ou 4 campos) e atalho "Já tenho este seguro" no fim de um pedido concluído ou de um pedido público confirmado, que pré-preenche o tipo. Aviso 60 e 30 dias antes da renovação, com ação "Pedir propostas" que abre o novo pedido com o tipo já escolhido. Dentro de cada seguro, os pedidos e as ofertas desse tipo (reutiliza os ecrãs existentes, só liga). Esforço cerca de 3 em 5 (tabela nova com RLS, lista, formulário, avisos). Valor 4 em 5.
- **C. Como no roadmap, com extração da apólice.** Carregar as condições particulares e preencher o seguro sozinho. Depende da 004b com IA (adiada, falta amostras reais) e da pergunta 11 do briefing jurídico. Esforço 5 em 5. Adiar: fica como evolução de B depois do piloto.

**Recomendação: B.** É a única que cria uma razão de regresso, usa o que já existe (pedidos, ofertas, sino, 005a) e não depende de nada pendente, exceto o email.

## Versão mínima que prova valor (B, mais pequena)

1. Tabela de seguros do cliente: tipo (da lista existente), seguradora (texto livre ou lista das 14 de referência), data de renovação, prémio anual opcional, nota curta. Privados do cliente por defeito.
2. Ecrã "Os meus seguros": cartões por seguro, ordenados pela renovação mais próxima, com "renova em N dias". Vazio com explicação e "Adicionar seguro".
3. Dentro do seguro: renovação, pedidos e ofertas do mesmo tipo (ligações aos ecrãs atuais, sem redesenhar).
4. Aviso a 60 e 30 dias no sino que já existe nos três perfis. Email só quando houver Brevo e domínio (pendente do Henrique); a feature vale sem email, mas o retorno será menor, e o piloto deve saber disso.
5. "Pedir propostas" abre o novo pedido com o tipo escolhido. Fluxo neutro: o cliente escolhe a quem pede (escritórios com acesso ou pedido público), sem sugerir escritório.

## Cortar ou adiar

- Extração automática da apólice (C), "Comparar preços" a partir de uma apólice e "Pedir alteração" (ficam no backlog).
- Partilha do seguro com o escritório. Na V1 o seguro é só do cliente; o mediador não o vê (evita decisão de consentimento nova). Reavaliar depois: é o que dá ao mediador a lista de renovações da carteira, e pode ser o maior valor para quem paga.
- Anexar o PDF da apólice ao seguro (o arquivo de documentos já existe; ligação fica para depois).
- Valor segurado, coberturas, matrícula e outros campos. Só o mínimo para o aviso.
- Avisos de documentos a atualizar (feature separada).
- Notificações push.
- Qualquer ordenação ou destaque de escritório no "Pedir propostas".

## Riscos

- **Adoção (o maior).** O cliente tem de escrever à mão dados que a app não precisa para o seu pedido atual. Se não vir valor imediato, não preenche e a feature fica vazia. Mitigação: atalho no fim de um pedido, 3 campos obrigatórios (tipo, seguradora, data), e a métrica de ativação acima como critério de corte.
- **RGPD.** Dados de apólice são pessoais, mas não são dados de saúde em si. O tipo "Saúde" pode inferir condição; tratar como dado normal, visível só ao cliente, com apagamento junto com a conta (007a) e incluído no apagamento e exportação. O admin não os vê (só contagens). Incluir no briefing jurídico (`08-juridico.md`) que existe este novo tratamento, mesmo sem partilha. Se a V2 partilhar com escritórios, precisa de novo consentimento e do parecer.
- **Regulatório (ASF).** O aviso "Pedir propostas" é um empurrão a mudar de seguro. Tem de ser neutro: sem frases de poupança ("pode pagar menos"), sem promessa de preço, sem preferência de escritório. Texto revisto pelo jurista, como as ofertas indicativas da 006.
- **Confiança.** Data errada gera aviso errado e perda de confiança. O cliente declara, a app não valida: texto "data indicada por si". Sem cálculo automático de renovação.
- **Suporte.** Baixo: dados declarados, sem integração com seguradoras. Cuidado com o aviso repetido e com seguros apagados ou pedidos duplicados (limites da 006c contam o pedido público; o "Pedir propostas" passa pelos mesmos limites).
- **Dependências.** Parecer jurídico antes de clientes reais (já é pré-requisito de tudo); email pendente de Brevo e domínio. Nenhuma bloqueia o desenvolvimento.
- **Efeito no escritório.** Sem partilha na V1, o mediador não ganha nada diretamente com a feature, só indiretamente (pedidos mais cedo). Convém dizê-lo ao piloto para não gerar expectativa.

## Veredicto

**Avançar mais pequeno: opção B.** Não avançar a feature como está no roadmap: "por seguro" com pedidos e propostas lado a lado repete o que a 005a e a 006 já entregam. O valor novo está nos dados que ainda não existem (o seguro que o cliente já tem e a sua renovação) e no aviso que traz o cliente de volta.

Alternativa mais barata se o Henrique achar B ainda grande: só o aviso de renovação sobre os pedidos já feitos (o "válido até" da oferta confirmada vira data de renovação a um ano), sem tabela nova nem formulário. Cobre só quem já fechou negócio pela app, ou seja, quase ninguém no início, por isso não a recomendo como primeira versão.

Decisões para o Henrique (gate): (1) A, B ou C, recomendo B; (2) V1 sem partilha com o escritório, recomendo sim; (3) avançar sem email (só sino) até haver Brevo, recomendo sim, com a ressalva de menor retorno no piloto.
