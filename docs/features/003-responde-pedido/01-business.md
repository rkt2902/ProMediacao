# 01 Negócio: 003 O cliente responde ao pedido (documentos, dados e condições particulares, com progresso)

**Objetivo de negócio:** Fechar a metade do ciclo que a 002 deixou aberta: o cliente recebe o pedido e responde na app, num só sítio, vendo o que falta e quanto já fez. É aqui que nasce o valor que o Henrique quer medir (menos mensagens avulsas, menos "falta-me isto") e o ativo de diferenciação (arquivo de documentos do cliente, reutilizável entre pedidos). Para o mediador, o ganho é receber tudo ligado ao pedido certo, com a etapa a mudar sozinha para "documentos enviados". A 003 prova duas coisas: o cliente consegue responder sozinho, sem ajuda, num telemóvel; e a reutilização de documentos já poupa pedidos repetidos. Sem a 004 (revisão, IA, ficha) o mediador ainda não poupa tempo de introdução de dados: o tempo poupado só se mede com 003 e 004 juntas.

Para quem: clientes do escritório do Henrique (fase A do piloto, uso interno, sem pagamento) e o mediador que os acompanha. Clientes de teste até haver parecer jurídico.

**Métrica de sucesso:** em 3 semanas de uso real (clientes de teste ou, depois do parecer, reais):
- Principal: pelo menos 70% dos pedidos criados chegam à etapa "documentos enviados" sem o mediador ter de pedir os itens por fora (WhatsApp, email), contado pelo Henrique contra os pedidos da semana.
- Autonomia: pelo menos 8 em cada 10 clientes completam um pedido sem ajuda do mediador, em telemóvel, medido em 5 a 10 clientes de teste com cronómetro e observação.
- Tempo: um pedido de Automóvel (2 documentos, 3 dados) respondido em menos de 10 minutos do clique no email ao envio.
- Reutilização: a partir do 2.º pedido do mesmo cliente, pelo menos metade dos itens documento são preenchidos com um documento já no arquivo (sinal de que o arquivo vale a pena).
- Fiabilidade: 0 uploads perdidos ou associados ao pedido errado; no máximo 1 em 10 envios falha por tamanho ou formato (se falhar mais, a mensagem e os limites estão mal).

**Versão mínima que prova valor:**
- Ecrã do pedido do cliente (em "Os meus pedidos"): lista do que falta, item a item, com estado (por enviar, enviado), barra de progresso (n de N itens) e as 4 etapas já existentes.
- Itens Documento: carregar ficheiro por item, com limites claros (tipos permitidos PDF, JPG, PNG, HEIC; máximo 10 MB por ficheiro e 5 ficheiros por item, a confirmar pelo supabase-dev); no telemóvel, tirar foto com a câmara é um caminho de primeira classe (é como a maioria vai enviar o CC). Substituir e remover um ficheiro enquanto o pedido não passa para análise.
- Itens Dado: campo de texto simples (um texto livre por item, sem validações por tipo de dado; as validações e o preenchimento estruturado são a 004).
- Condições particulares: se o mediador as ativou, o cliente pode enviar esse documento em vez dos documentos um a um; os itens Documento ficam marcados "coberto pelas condições particulares" e deixam de contar para o progresso. Os itens Dado continuam a pedir-se (a extração só é decidida na 004).
- Enviar: botão "Enviar ao escritório" só ativo com tudo respondido (ou coberto); passa o pedido de "criado" para "documentos enviados", gera notificação in-app para o mediador (mecanismo genérico da 002, aberto agora ao mediador) e fica em leitura para o cliente. Envio parcial: guardar rascunho automático sim, enviar incompleto não (decisão 1 abaixo).
- Arquivo mínimo: cada documento carregado fica no arquivo do cliente e, ao responder a outro pedido, a app sugere "Já tem este documento (CC, enviado em ...). Usar?"; o cliente confirma. Sem ecrã próprio de gestão do arquivo (validade, avisos, onde é usado): só a sugestão no pedido e remover (apagar) um documento, por RGPD.
- Mediador (só leitura, sem revisão): na ficha do cliente, no pedido, vê quais itens foram respondidos e pode abrir/descarregar o documento. Aprovar, pedir novo, pré-visualização com checklist: 004.
- Armazenamento: Supabase Storage em bucket privado, UE (eu-west-1), acesso só por URL assinada de curta duração e só pela mesma regra de concessão ativa da 002; o admin nunca acede.

**Cortar ou adiar:**
- Revisão do mediador (aprovar, pedir novo com nota), extração por IA, ficha, análise antes de exportar, PDF e Excel: 004.
- Ecrã de gestão do arquivo (validade, avisos de "morada com mais de 6 meses", onde cada documento é usado): depois da 004, só se a reutilização se confirmar na métrica.
- Pré-visualização de PDFs dentro da app, recorte/endireitamento de fotos, compressão inteligente: só se o tamanho dos ficheiros causar falhas medidas.
- Validação de conteúdo (verificar se a foto é de facto um CC, legibilidade, ficheiro duplicado): é trabalho da 004.
- Lembretes automáticos, push, SMS, WhatsApp; o cliente pedir ao escritório mais prazo ou comentar um item.
- Preenchimento de dados com estrutura (morada em campos, datas com calendário, listas para coberturas): um texto livre chega para provar o fluxo; estruturar na 004 quando se souber o que a extração produz.
- Várias pessoas num pedido (condutor diferente do tomador, trabalhadores): as notas da lista dizem o que enviar a mais; sem modelo próprio.
- Antivírus avançado e deteção de conteúdo malicioso para além de validar tipo e tamanho (ver riscos).

**Riscos:**
- Legal e RGPD (o maior): é a primeira vez que a app guarda ficheiros com dados pessoais e, nos tipos Vida, Saúde e Vida Habitação, documentos de saúde (art. 9.º). O texto de consentimento ainda é `v0-rascunho`: nada de clientes reais antes do parecer jurídico. Pontos para o jurista: prazo de conservação dos ficheiros, apagar a pedido (a 003 implementa o apagar do cliente; o que acontece às cópias já descarregadas pelo mediador é do jurista), e o que acontece ao arquivo quando a concessão é retirada (a 002 já oculta pedidos; os ficheiros têm de seguir a mesma regra, sem cache e sem URL assinada válida depois da retirada).
- Segurança de dados: bucket privado, RLS em `storage.objects` alinhada com a concessão ativa; nome do ficheiro no armazenamento sem dados pessoais (identificadores, não "CC_JoaoSilva.pdf"); URL assinada curta; sem listagem pública. Falha aqui é pior do que falha em qualquer outro ecrã da app. Pede opus e matriz de isolamento nova (cliente A, cliente B, MA, MB, admin, anónimo) antes do fecho, como na 001 e 002.
- Confiança: o cliente sobe o CC e dados de saúde numa app nova de um escritório. O ecrã tem de dizer, em linguagem simples, quem vê o quê, com ligação a "Com quem partilho" e a opção de apagar. Um upload perdido ou "enviado" sem ter chegado destrói a confiança de uma vez (mitigação: só mostrar "enviado" após confirmação do servidor; offline bloqueia; progresso por ficheiro).
- Tamanho e formato: fotos de telemóvel têm 3 a 12 MB (HEIC no iPhone); PDFs digitalizados vão a 20 MB ou mais; ligações móveis fracas. Mitigação: limite por ficheiro, recusa com mensagem clara e conselho ("tire a foto numa só página"), conversão ou aceitação de HEIC a decidir pelo supabase-dev e flutter-dev. Custo de armazenamento: o plano gratuito do Supabase tem 1 GB de armazenamento e 50 MB por ficheiro; um piloto com poucas dezenas de pedidos cabe, mas um escritório real (centenas de clientes, 5 a 10 documentos cada) passa o gratuito. Pergunta a fazer ao Henrique mais tarde: plano Pro (cerca de 25 USD por mês, valor a confirmar) é custo do piloto B.
- Ficheiros maliciosos: validar extensão e tipo MIME e limite de tamanho no servidor (não só na app); não abrir nem processar conteúdo na 003; o mediador descarrega, não executa. Antivírus fica como risco aceite no piloto A.
- Custo de suporte: médio, o mais alto até agora. Dúvidas previsíveis: "não consigo carregar a foto" (tamanho, formato, permissões de câmara no navegador do telemóvel), "enviei mas o escritório diz que não recebeu", "como apago isto". Mitigação: mensagens de erro específicas e estado de cada ficheiro visível ao cliente e ao mediador.
- Dependências: o aviso de email da 002 ainda não sai (sem fornecedor de email, decisão de 27/11). Sem email o cliente só chega ao pedido por convite/sino e a 003 não se testa de ponta a ponta com um cliente real. Escolher o fornecedor (Brevo + domínio) é pré-requisito prático desta feature.
- Reutilização mal feita: sugerir um documento antigo errado (CC caducado, morada antiga) induz erros no mediador. Mitigação: mostrar sempre a data de envio e o cliente confirma; a validade e os avisos ficam para depois.

**Decisões em aberto (para o gate 1):**

1. Envio de um pedido incompleto
   - A) Só se pode enviar com tudo respondido ou coberto; o rascunho guarda-se automaticamente (recomendado). Simples e o mediador só é notificado quando há o que ver.
   - B) Permitir enviar parcialmente, o mediador vê o que falta; mais flexível, mas multiplica estados e notificações.
   - C) Enviar parcial, com marca "incompleto" visível ao mediador.
   - Recomendação: A. Se o piloto mostrar clientes bloqueados por um item que não têm (ex.: "Caderneta predial"), passa-se a C com um botão "Não tenho este documento" por item.

2. Arquivo reutilizável: quanto entra na 003
   - A) Só a sugestão ao responder a outro pedido, mais remover um documento (recomendado). Dá o efeito mais valioso a custo baixo.
   - B) Nada de reutilização: cada pedido tem os seus ficheiros; o arquivo vem depois da 004.
   - C) Arquivo completo com ecrã, validade, avisos e "onde é usado".
   - Recomendação: A. B perde o diferenciador do produto; C é uma feature por si e pede o desenho e a validação de produto que ainda não existem.

3. Limites de ficheiro e formato
   - A) PDF, JPG, PNG e HEIC; 10 MB por ficheiro; 5 ficheiros por item (recomendado, a confirmar com supabase-dev e o plano Supabase).
   - B) Só PDF e JPG, sem HEIC: simples, mas bloqueia iPhones.
   - C) Compressão e conversão automáticas no cliente.
   - Recomendação: A. C só se a métrica de falhas ficar acima de 1 em 10.

4. Condições particulares e itens Dado
   - A) Cobrem apenas os itens Documento; os Dado continuam a pedir-se (recomendado até a 004 provar a extração).
   - B) Cobrem tudo: o cliente envia só as condições particulares e o mediador passa os dados à mão.
   - Recomendação: A. A promessa de B depende da extração (004); antes dela, os dados em falta ficariam do lado do mediador, que é o que se quer evitar.

5. Notificação ao mediador
   - A) Notificação in-app (o sino da 002, estendido ao mediador) mais uma etiqueta "Documentos enviados" na ficha do cliente e na lista de Clientes (recomendado).
   - B) Só a etapa e a etiqueta, sem sino.
   - C) Também email ao mediador.
   - Recomendação: A. Email só depois do fornecedor estar escolhido; sem aviso o mediador tem de abrir a lista para saber que há trabalho.

6. Fornecedor de email: antes da 003 ou em paralelo
   - A) Escolher já Brevo e domínio (decisão de 26/11), para o email do pedido sair (recomendado).
   - B) Avançar sem email, só sino e convite.
   - Recomendação: A. Sem email real a métrica principal não se mede com clientes de verdade.

**Veredicto:** avançar, com o âmbito acima. É a feature que dá valor ao cliente e fecha a fase A com a 004. É também a mais arriscada até agora (ficheiros pessoais e de saúde): avançar só com a regra de isolamento do armazenamento tão testada como a das tabelas, e nenhum cliente real antes do parecer jurídico. Não avançar com mais do que isto: arquivo completo, validação de conteúdo, estrutura de dados e lembretes adiam a 004, que é a que mede o tempo poupado.
