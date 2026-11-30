# 02 Spec: 004a Revisão do mediador, ficha manual e exportação (PDF e Excel)

**Problema:** O mediador recebe os documentos da 003 mas revê, pede de novo e copia os dados para a ficha por fora da app (WhatsApp, Word, Excel).

**Objetivo:** O mediador revê cada item, pede de novo o que não serve, preenche a ficha, vê o que falta, exporta PDF e Excel e passa o pedido a "em análise" e "enviado às seguradoras", tudo na app e sem IA.

Pressupostos (recomendações A do `01-business.md`, até ao gate 1): 004a e 004b separadas; sem IA na 004a. **Tipos de arranque (a confirmar pelo Henrique, o bizdev não os nomeia): Automóvel, Multirriscos Habitação e Vida**; os outros 10 tipos só têm a ficha genérica. Já existe: pedidos, etapas 1 a 4, `request_items`, ficheiros e URL assinada de 60 s (`sign-file-url`), sino do mediador, auditoria, retirada de concessão. Novo: revisão por item, ficha, exportação, transições 2 para 3 e 3 para 4.

## Modelo (resumo, sem esquema)

- **Revisão de item**: estado por item: "Por rever" (por omissão), "Aceite", "Pedido de novo" (com nota obrigatória, 1 a 500 caracteres). A nota fica no histórico do item.
- **Ficha**: um conjunto de campos por pedido, em 3 blocos: Tomador, Seguro, Específicos do tipo. Cada campo tem: valor, **origem** (`cliente`, `mediador`, `ia`), **estado** (`confirmado`, `a_confirmar`) e, opcionalmente, referência ao item/documento de onde veio. Na 004a todo o valor escrito pelo mediador tem origem `mediador` e estado `confirmado`; o valor de um item Dado do cliente entra como origem `cliente`, `a_confirmar` até o mediador o aceitar.
- **Etapa**: 2 para 3 ("em análise") e 3 para 4 ("enviado às seguradoras") por ação do mediador, só por servidor.
- **Exportação**: gera-se um ficheiro por pedido; registo de auditoria (quem, quando, formato), sem conteúdo.

## User stories

1. Como mediador, quero rever cada item recebido, para decidir se serve.
   - 1.1 Dado um pedido na etapa 2 ou 3, Então vejo cada item com a resposta (texto, ou ficheiros com "Abrir" e "Descarregar", como na 003 6.3) e o estado "Por rever", "Aceite" ou "Pedido de novo".
   - 1.2 Dado um item, Quando carrego "Aceitar", Então passa a "Aceite" e posso desfazer ("Voltar a rever") enquanto o pedido não for "enviado às seguradoras".
   - 1.3 Dado "Pedir de novo", Então é obrigatório escrever o motivo (1 a 500 caracteres; vazio ou só espaços recusado com "Escreva o motivo para o cliente").
   - 1.4 Dado um pedido na etapa 1, Então não há revisão: vejo só o progresso (003 6.5).
   - 1.5 Dado "Aceitar tudo", Então aceita só os itens "Por rever" com resposta, com confirmação ("Aceitar n itens?").

2. Como cliente, quero saber o que tenho de enviar de novo e porquê, para corrigir depressa.
   - 2.1 Dado um item "Pedido de novo", Quando o mediador confirma, Então o cliente recebe 1 notificação no sino ("<Escritório> pediu de novo: <nome do item>"), sem dados de saúde nem a nota no texto da notificação, e 1 por revisão (vários itens pedidos de uma vez: 1 só notificação com a contagem).
   - 2.2 Dado o pedido do cliente, Então só os itens "Pedido de novo" voltam a ser editáveis, com a nota do mediador visível e o estado "Por enviar de novo"; os restantes mantêm-se em leitura.
   - 2.3 Dado o cliente que volta a responder, Quando carrega "Enviar ao escritório", Então valida-se que todos os itens reabertos têm resposta nova; o item volta a "Por rever", o mediador recebe 1 notificação e a nota anterior fica no histórico.
   - 2.4 Dado a nova resposta, Então a anterior deixa de ser acessível ao mediador (substituída, regras da 003 de apagar do Storage); a nota fica.
   - 2.5 Dado um pedido com itens reabertos, Então a etapa continua "Documentos enviados" (ver decisão 2); o cliente vê "O escritório pediu de novo n itens".

3. Como mediador, quero preencher a ficha do pedido, para a ter completa num só sítio.
   - 3.1 Dado um pedido na etapa 2 ou 3, Então vejo a ficha com os campos genéricos e os do tipo (secção "Campos da ficha"), com os itens Dado do cliente já preenchidos (origem "Cliente", "A confirmar").
   - 3.2 Dado um campo, Quando escrevo, Então guarda-se sozinho (1 s sem escrever, "Guardado"), origem "Mediador", estado "Confirmado"; limite 500 caracteres por campo (1000 nas observações).
   - 3.3 Dado um campo "A confirmar", Quando o aceito ou edito, Então passa a "Confirmado".
   - 3.4 Dado campos com formato (NIF 9 dígitos, datas dd/mm/aaaa, valores em euros, ano 4 dígitos), Então valida-se ao sair do campo com erro em PT-PT ("O NIF tem 9 dígitos"); um valor inválido não impede guardar, mas conta como "em falta" na exportação (aviso, 5.2).
   - 3.5 Dado a retirada da concessão a meio, Então a ficha deixa de abrir de imediato ("Sem acesso") e as edições por guardar não são gravadas.
   - 3.6 Dado a ficha, Então cada campo mostra a origem e, se vier de um item, "Ver documento" que o abre ao lado (desktop) ou em ecrã seguinte (telemóvel).

4. Como mediador, quero ver o que falta, para não exportar uma ficha incompleta sem saber.
   - 4.1 Dado a ficha, Então o topo mostra "n de N campos obrigatórios preenchidos" e a lista "O que falta" com ligação a cada campo; os itens não "Aceite" e os campos "A confirmar" aparecem também.
   - 4.2 Dado todos os obrigatórios preenchidos, itens aceites e campos confirmados, Então o resumo diz "Ficha completa".
   - 4.3 Dado um campo obrigatório vazio, Então o resumo é calculado no servidor ao exportar (não só na app).

5. Como mediador, quero exportar a ficha em PDF e Excel, para a introduzir nas plataformas das seguradoras.
   - 5.1 Dado a ficha, Quando carrego "Exportar PDF" ou "Exportar Excel", Então descarrega-se um ficheiro com nome `<tipo>-<data>.pdf|.xlsx` (sem nome do cliente no nome do ficheiro).
   - 5.2 Dado campos obrigatórios em falta, itens por rever ou campos "A confirmar", Então aparece "A ficha tem n pontos por resolver. Exportar mesmo assim?" e, se confirmo, o ficheiro sai com esses campos marcados "Em falta" ou "A confirmar".
   - 5.3 Dado o PDF, Então tem: cabeçalho (tipo, escritório, data), os 3 blocos com rótulo e valor, a origem de cada campo em letra pequena, lista "Documentos recebidos" (nome, data, estado) e nota de pontos por resolver; A4, selecionável (texto, não imagem), legível em 1 a 3 páginas para um pedido típico.
   - 5.4 Dado o Excel (.xlsx), Então tem uma folha "Ficha" (colunas: Bloco, Campo, Valor, Origem, Estado) e uma folha "Documentos"; valores de NIF e telefone como texto (sem perder zeros), euros como número com formato, datas como data.
   - 5.5 Dado uma célula que começa por `=`, `+`, `-` ou `@`, Então é escrita como texto literal (sem injeção de fórmulas).
   - 5.6 Dado a exportação, Então regista-se auditoria (quem, quando, formato, n.º de pontos por resolver), só INSERT, e o pedido mostra "Exportado em <data>" (não altera a etapa).
   - 5.7 Dado campos longos (observações), Então o PDF quebra linha sem cortar e o Excel ativa quebra de linha na célula.
   - 5.8 Dado um nome de escritório ou valor com acentos ou caracteres como `ç`, `ã`, `€`, `º`, Então aparecem corretos nos dois ficheiros.

6. Como mediador, quero avançar o pedido, para o cliente saber em que ponto está.
   - 6.1 Dado um pedido na etapa 2 com todos os itens "Aceite" ou cobertos pelas condições particulares, Quando carrego "Passar a em análise", Então a etapa passa a 3 (atomicamente, no servidor); com itens por rever, o botão explica "Faltam n itens por rever".
   - 6.2 Dado a etapa 3 e uma exportação feita, Quando carrego "Marcar como enviado às seguradoras", Então a etapa passa a 4 com confirmação; sem exportação prévia, o botão está desativado com "Exporte a ficha primeiro".
   - 6.3 Dado a etapa 4, Então a ficha e os itens ficam em leitura e a exportação continua possível; não há regressão de etapa (ver decisão 3).
   - 6.4 Dado cada passagem, Então o cliente recebe 1 notificação ("O seu pedido de <tipo> está em análise" / "foi enviado às seguradoras") e o texto da etapa na sua lista muda; auditoria (quem, quando, de, para).
   - 6.5 Dado a lista de Clientes, Então a "etapa mais avançada" e as etiquetas refletem as etapas 3 e 4.
   - 6.6 Dado dois mediadores a agir ao mesmo tempo, Então o segundo vê "O pedido já mudou de estado" e a vista recarrega; nada fica duplicado.

## Campos da ficha

Genéricos (todos os tipos): **Tomador**: nome completo*, NIF*, data de nascimento*, morada*, email, telefone. **Seguro**: tipo, data de início pretendida, apólice atual (seguradora, n.º, validade), observações. (* obrigatório)

Específicos (arranque; "I" do catálogo `tipos-de-seguro.md`):
- **Automóvel**: matrícula*, marca e modelo*, data da matrícula*, n.º de carta de condução*, data da carta*, coberturas pretendidas*, franquias (danos próprios), condutor diferente do tomador (sim/não; nome, data de nascimento, n.º de carta).
- **Multirriscos Habitação**: morada do risco* (se diferente), área em m²*, n.º de assoalhadas, n.º de WC, ano de construção*, ano das obras (canalização, eletricidade), capital do edifício*, capital do recheio*.
- **Vida**: capital seguro ou em dívida*, profissão*, prazo (anos)*, fumador (sim/não), nota livre de saúde (só texto do mediador, não obrigatória).

Os restantes 10 tipos: só os genéricos mais "Dados do pedido" (um campo de texto por cada item Dado do tipo, com o rótulo do catálogo). Saúde, acidentes de trabalho, etc. com campos próprios ficam para depois da medição.

## Fora de âmbito

- Extração com IA, análise por IA, sugestões de valores e qualquer chamada a terceiros (004b).
- Templates por escritório ou da plataforma, mapeamento por seguradora (fase 2); catálogo do admin.
- Campos específicos dos outros 10 tipos; campos configuráveis pelo escritório.
- Pré-visualização do PDF exportado dentro da app; envio da ficha por email; assinatura; guardar histórico de versões da ficha exportada (guarda-se só o registo de auditoria).
- Edição de itens do pedido (acrescentar/retirar), comentários livres, chat com o cliente.
- Recuar etapa; reabrir pedido "enviado às seguradoras"; propostas (006).
- Painel de admin com métricas de tempo (o tempo mede-se por auditoria, fora desta feature).

## Estados a cobrir

| Estado | Comportamento |
| --- | --- |
| Vazio | Pedido sem respostas: "Ainda sem respostas"; ficha sem valores: campos vazios com "Em falta"; "O que falta" vazio: "Ficha completa"; histórico de itens sem pedidos novos: sem secção. |
| A carregar | Skeleton nos itens e na ficha; "A gerar PDF/Excel" com botão bloqueado (anti duplo clique); "A preparar" ao abrir ficheiro; botões de etapa com indicador. |
| Erro | PT-PT formal, "Tentar novamente", sem perder o escrito: falha ao guardar campo ("Não guardado", mantém o valor), ao exportar, ao pedir de novo (nada muda), conflito de etapa (6.6), URL expirada ("Abrir de novo"). |
| Offline | Aviso visível; ficha editável com valores marcados "Por guardar" que gravam ao voltar a ligação; aceitar, pedir de novo, exportar e mudar etapa bloqueados; nunca mostrar como guardado ou exportado o que o servidor não confirmou. |
| Sem permissão | Pedido de outro escritório ou concessão retirada: "Sem acesso", sem revelar existência nem motivo (D1 da 002); admin e anónimo: 0 linhas; cliente: sem ficha (ver decisão 1); pedido na etapa 1: sem revisão nem ficha. |
| Conteúdo longo | Nomes de ficheiro truncados; notas e observações com quebra de linha; ficha longa com scroll e barra de "O que falta" sempre acessível; muitos itens paginados; PDF e Excel sem cortar texto. |
| Responsivo | Telemóvel, tablet e desktop: revisão e ficha em ecrãs sequenciais no telemóvel, documento ao lado da ficha no desktop; todas as ações nos três tamanhos. |

## Dados e permissões

| Dado | Lido por | Escrito por | Regra (RLS) | Novo? |
| --- | --- | --- | --- | --- |
| Revisão do item (estado, nota, autor, data) e histórico | Mediadores do escritório com concessão ativa; cliente titular só vê estado e nota do **seu** item reaberto | Mediador com concessão ativa, só por função de servidor (valida etapa 2 ou 3) | 0 linhas para admin, anónimo, outro escritório e concessão retirada; sem DELETE | Novo |
| Ficha (campos, valor, origem, estado, ref. ao item) | Só mediadores do escritório com concessão ativa (decisão 1) | Mediador com concessão ativa, etapa 2 ou 3; cliente nunca | Retirada oculta de imediato (voltam se reaceitar); sem acesso do cliente nem do admin | Novo |
| Exportação (registo: quem, quando, formato, pendentes) | Mediadores do escritório | Só servidor | Só INSERT; sem conteúdo da ficha | Novo |
| Ficheiro gerado (PDF/Excel) | O mediador que exporta, no momento | Gerado a pedido, não guardado (decisão 4) | Não existe em Storage; sem URL pública | Novo |
| Etapa do pedido (2 para 3, 3 para 4) | Cliente e mediadores | Só função de servidor, mediador com concessão ativa, transições válidas | Cliente não altera a etapa; transições inválidas recusadas | Alteração |
| Notificações ao cliente (pedido de novo, mudanças de etapa) | Só o cliente destinatário | Só servidor | 0 linhas para mediador, admin e terceiros; sem dados de saúde no texto | Alteração |
| Auditoria (revisão, etapa, exportação) | Mediadores do escritório; cliente só o que lhe diz respeito | Só servidor | Só INSERT | Alteração |

Matriz de isolamento (qa, contra a base de dados, como 001 a 003). Esperado: MA (concessão ativa) lê/escreve revisão e ficha do pedido de C1 em etapa 2 ou 3; recusado em etapa 1, para C3 (pendente), C4 (retirada), C2 destinado a B, MB, admin, anónimo e C1 (escrever ficha ou etapa; C1 só lê o estado e nota do seu item reaberto). Transições fora de 2 para 3 e 3 para 4, ou com itens por rever, recusadas. Após retirada, MA obtém 0 acessos no pedido seguinte. Uma divergência bloqueia o fecho.

## 004b (próxima, só planeada)

Âmbito previsto: extração por IA (edge function UE, Claude Haiku, chave só no servidor) de CC e PDFs digitais para pré-preencher a ficha; análise antes de exportar (campos em falta, inconsistências); limites por pedido e por dia; tabela de uso (tokens, custo, sem conteúdo); modo "sem IA" por pedido. Condicionada à chave, ao parecer jurídico e à amostra real.

O que a 004a deixa preparado, para a 004b não precisar de migração destrutiva:
- Campo da ficha com **origem** (`cliente`, `mediador`, `ia`) e **estado** (`confirmado`, `a_confirmar`) desde já, mais referência ao item/documento e **página** (opcional).
- Campo com **valor atual** e valor **sugerido** (nulo na 004a), para medir a precisão da IA (sugerido vs. final do mediador) sem apagar nada.
- A exportação já sabe marcar "A confirmar" e a lista "O que falta" já inclui campos por confirmar.
- Chaves de campo estáveis (identificador por tipo e campo, não o rótulo), para mapear por seguradora e por extração.
- Sem coluna nem tabela de IA: a 004b acrescenta as suas.

## Decisões em aberto

| Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- |
| 1. O cliente vê a ficha? | Não: vê só estado e nota dos itens pedidos de novo. Simples, não mostra dados internos do mediador (observações, "a confirmar") | Vê a ficha em leitura. Transparência, mas pode confundir, expõe notas e erros intermédios | Vê só os campos que ele próprio escreveu | A. A ficha é ferramenta do escritório; o cliente já vê as suas respostas. Reavaliar na 004b |
| 2. Etapa quando o cliente tem itens por reenviar | Fica em "Documentos enviados" (2); itens reabertos individuais | Volta a 1 "Pedido criado": pedido inteiro editável | Nova subetapa visível "A aguardar o cliente" | A. Evita regressões de etapa e não reabre o que já foi aceite; o texto "pediu de novo n itens" resolve a mensagem. C só se o design pedir |
| 3. Recuar etapa (3 para 2, 4 para 3) | Não permitido | Permitido só com motivo registado | Permitido sem motivo | A. Mais simples e auditável; erro do mediador resolve-se por pedido novo. Rever na fase A se acontecer |
| 4. Onde se geram PDF e Excel | No cliente (Flutter, pacotes `pdf` e `excel`/`xlsio`): sem servidor, sem armazenar, funciona com a ficha já em memória; o servidor só valida pendentes (4.3) e regista | No servidor (edge function): ficheiro igual em todos os clientes, mas passa dados pessoais pela função e é preciso gerir fontes e bibliotecas em Deno | Servidor, guardando o ficheiro no Storage com histórico | A. Menos peças e nenhum ficheiro com dados fica guardado; testa-se com golden de texto e de células. B só se o PDF no navegador falhar em fontes ou acentos |
| 5. Tipos de arranque | Automóvel, Multirriscos Habitação, Vida (assumidos) | Outros 3, à escolha do Henrique | Só 1 tipo | A, a confirmar. O bizdev pede ao Henrique os 3 de maior volume; mudar só altera a secção "Campos da ficha" |
| 6. Aceitar item com campo da ficha `a_confirmar` | Aceitar o documento não confirma o campo; confirmam-se à parte | Aceitar o item confirma os campos que dele vieram | Pergunta ao aceitar | A. Aceitar o documento (legível, correto) é diferente de confirmar o valor transcrito; prepara o comportamento da 004b |
