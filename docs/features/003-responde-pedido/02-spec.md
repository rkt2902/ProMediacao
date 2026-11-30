# 02 Spec: 003 O cliente responde ao pedido (documentos, dados e condições particulares, com progresso)

**Problema:** O cliente recebe o pedido mas só o vê em leitura: continua a enviar documentos por mensagem avulsa e o mediador não sabe o que já chegou.

**Objetivo:** O cliente responde item a item na app, vê o progresso, e ao enviar o pedido passa a "documentos enviados" e o mediador é avisado e pode abrir os ficheiros.

Pressupostos: as 6 recomendações A do `01-business.md` (gate 1, 29/11) mais a compressão no cliente pedida pelo Henrique. Já existe (002): pedidos, `request_items` (um id por item), etapas, "Os meus pedidos", sino e notificações do cliente, auditoria. Novo: bucket e RLS de ficheiros, respostas, arquivo, envio, notificação ao mediador, compressão, email do Brevo (configuração, não ecrã).

## Modelo (resumo, sem esquema)

- **Resposta a item Documento**: 1 a 5 ficheiros por item. **Resposta a item Dado**: um texto livre (até 1000 caracteres).
- **Ficheiro**: pertence ao cliente (arquivo) e é ligado ao item do pedido por referência: reutilizar um documento não o copia no Storage. Caminho no Storage só com identificadores (`<cliente>/<ficheiro>.<ext>`), nunca nomes pessoais; o nome original fica só na base de dados.
- **Etapa**: 1 para 2 ("documentos enviados") quando o cliente envia. A partir daí o pedido fica em leitura para o cliente.
- **Notificação**: o mecanismo da 002 passa a ter também destinatário mediador.

## User stories

1. Como cliente, quero ver o que falta no pedido e o meu progresso, para responder sem perguntar ao escritório.
   - 1.1 Dado um pedido na etapa 1, Então vejo cada item com estado "Por enviar" ou "Enviado" (Documento: tem 1 ou mais ficheiros; Dado: texto não vazio), a nota do tipo e a barra "n de N itens".
   - 1.2 Dado o progresso, Então N conta só itens que ainda exigem resposta (os cobertos por condições particulares, 4.2, saem de N); a barra chega a 100% só com todos respondidos.
   - 1.3 Dado o ecrã, Então diz em linguagem simples quem vê os ficheiros (o escritório do pedido, mais ninguém), com ligação a "Com quem partilho" e a opção de apagar.
   - 1.4 Dado um pedido com etapa 2 ou superior, ou acesso retirado, Então todos os controlos de resposta estão ocultos e vejo só o estado.

2. Como cliente, quero carregar documentos (incluindo foto com a câmara) com ficheiros pequenos, para não falhar por tamanho e não ocupar espaço à toa.
   - 2.1 Dado um item Documento, Quando escolho ficheiros ou "Tirar foto" (telemóvel), Então aceita PDF, JPG, PNG e HEIC; outro tipo é recusado antes do upload com "Formato não suportado. Use PDF, JPG, PNG ou HEIC".
   - 2.2 Dado um item com 5 ficheiros, Então o 6.º é recusado com "Máximo de 5 ficheiros por item".
   - 2.3 Dado uma imagem (JPG, PNG, HEIC), Quando é escolhida, Então no cliente e antes do upload: aplica-se a orientação EXIF, redimensiona-se para no máximo 2000 px no lado maior (nunca ampliar), converte-se para JPEG com qualidade 80 (HEIC e PNG incluídos) e removem-se os metadados EXIF (incluindo localização).
   - 2.4 Dado uma foto de telemóvel de 12 MP (3 a 12 MB), Então o ficheiro enviado tem no máximo 2 MB (meta típica abaixo de 1 MB; verificado com 5 amostras reais: CC, carta de condução, caderneta, fatura, apólice).
   - 2.5 Dado um documento comprimido, Então continua legível: lado maior ≥ 1600 px quando o original o tinha, e na amostra de 5 documentos todo o texto impresso é legível a 100% de zoom, por revisão manual do qa (sem texto ilegível que o original tinha).
   - 2.6 Dado uma imagem de entrada, Então aceita-se até 25 MB antes da compressão; acima disso, recusa com "Ficheiro demasiado grande (máximo 25 MB). Tire a foto de novo com menos resolução".
   - 2.7 Dado um HEIC que o navegador não consegue converter, Então não é enviado e vejo "Não foi possível ler esta foto. Tire-a de novo ou guarde-a como JPG" (nada fica a meio).
   - 2.8 Dado um PDF, Então é enviado sem alterar o conteúdo (não há compressão de PDF, ver decisão 1); limite 10 MB. Acima de 10 MB, recusa com "O PDF tem mais de 10 MB. Digitalize em menor qualidade ou envie fotos das páginas".
   - 2.9 Dado qualquer ficheiro, Então o servidor revalida tipo (PDF, JPEG, PNG) e máximo 10 MB; um upload direto à API fora destes limites é recusado.
   - 2.10 Dado um upload, Então vejo progresso por ficheiro (a comprimir, a enviar, enviado); "Enviado" só aparece após confirmação do servidor; falha deixa o ficheiro com "Falhou" e "Tentar novamente", sem duplicados.
   - 2.11 Dado um item na etapa 1, Então posso substituir ou remover um ficheiro; o remover apaga-o do Storage se não for usado noutro item ou pedido.

3. Como cliente, quero responder aos itens Dado com texto, para completar o pedido.
   - 3.1 Dado um item Dado, Então tem um campo de texto livre (máx. 1000 caracteres, contador a partir de 900), sem validação de formato.
   - 3.2 Dado texto escrito, Então guarda-se sozinho como rascunho (após 1 s sem escrever) com indicação "Guardado"; ao voltar mais tarde, está lá.

4. Como cliente, quero reutilizar documentos que já enviei e usar as condições particulares, para não repetir trabalho.
   - 4.1 Dado um item Documento de catálogo para o qual já tenho documento no arquivo, Então vejo "Já tem este documento (<nome do item>, enviado em <data>). Usar?"; só passa a resposta se eu confirmar; pode recusar e carregar outro. Itens livres não têm sugestão.
   - 4.2 Dado um pedido com condições particulares ativas, Quando envio esse documento, Então todos os itens Documento ficam "Coberto pelas condições particulares" e saem do progresso; os itens Dado continuam por responder. Se removo as condições, os itens voltam a "Por enviar".
   - 4.3 Dado o arquivo, Quando apago um documento (confirmação com "Está usado em: <pedidos>"), Então é apagado do Storage e removido dos itens onde está usado; um pedido já enviado fica com o item "Removido pelo cliente" visível ao mediador. Ver decisão 2.
   - 4.4 Dado a reutilização, Então não se cria cópia do ficheiro (0 bytes novos no Storage).

5. Como cliente, quero enviar o pedido ao escritório, para o mediador começar a análise.
   - 5.1 Dado itens por responder, Então "Enviar ao escritório" está desativado e diz "Faltam n itens"; com tudo respondido ou coberto, fica ativo.
   - 5.2 Dado "Enviar", Então o servidor volta a validar (todos os itens respondidos, ficheiros existem) e só então passa a etapa 2, atomicamente; se a validação falhar, nada muda e vejo o item em falta.
   - 5.3 Dado o envio concluído, Então vejo "Enviado ao escritório" e o pedido fica só em leitura; duplo clique não envia duas vezes.
   - 5.4 Dado o envio, Então cada mediador do escritório com concessão ativa recebe 1 notificação ("<Cliente> enviou o pedido de <tipo>"), sem dados de saúde no texto; gera-se auditoria (quem, quando, pedido).
   - 5.5 Dado o envio, Então o servidor guarda quantos ficheiros e bytes foram enviados (métrica de armazenamento, sem conteúdo).

6. Como mediador, quero ser avisado e abrir o que o cliente enviou, para começar a trabalhar sem pedir nada por fora.
   - 6.1 Dado o mediador com sessão, Então vê o sino com não lidas (mesmo comportamento da 002, 7.3 a 7.7); abrir a notificação leva ao pedido.
   - 6.2 Dado a lista de Clientes e a ficha, Então um cliente com pedido na etapa 2 mostra a etiqueta "Documentos enviados" e a etapa 2 passa a contar como "mais avançada".
   - 6.3 Dado um pedido na etapa 2, Então o mediador vê cada item com a resposta: texto, ou ficheiros com nome, tipo, tamanho, data, e "Abrir" e "Descarregar" por URL assinada de 60 s gerada no momento; só leitura (sem aprovar nem pedir novo: 004).
   - 6.4 Dado a concessão retirada, Então o mediador deixa de poder abrir ficheiros de imediato: a URL assinada já emitida pode ainda viver até 60 s (risco aceite, ver Riscos) e novas URL são recusadas.
   - 6.5 Dado um pedido na etapa 1, Então o mediador vê o progresso (n de N) mas não os ficheiros nem o texto de rascunho.

7. Como equipa, quero a matriz de isolamento do armazenamento e das respostas testada contra a base de dados, como na 001 e 002.
   - Dados: escritórios A e B, MA, MB, C1 (ativa com A), C2 (ativa com A e B), C3 (pendente com A), C4 (retirada com A), admin, anónimo; pedidos de C1 em etapa 1 e 2.

   | Quem | Ação | Esperado |
   | --- | --- | --- |
   | C1 | carregar ficheiro para item do seu pedido (etapa 1) | permitido |
   | C1 | carregar para pedido de C2, ou para pedido seu em etapa 2+ | recusado |
   | C1 | ler / apagar os seus ficheiros (apagar só em etapa 1 ou pelo arquivo, 4.3) | permitido |
   | C1 | ler ficheiros de C2 | 0 linhas / recusado |
   | C1 | carregar PDF > 10 MB, ou tipo diferente de PDF/JPEG/PNG | recusado pelo servidor |
   | C1 | enviar pedido incompleto, ou de outro cliente | recusado |
   | MA | ler / gerar URL de ficheiros de pedido de C1 em etapa 2 | permitido |
   | MA | ler ficheiros de pedido em etapa 1, de C3, C4, ou de C2 destinado a B | recusado / 0 linhas |
   | MA | carregar, alterar ou apagar ficheiros ou respostas | recusado |
   | MB | ler ficheiros de pedidos destinados a A | recusado |
   | Admin | ler objetos do bucket, listar o bucket, ler respostas | recusado / 0 linhas |
   | Anónimo | qualquer ação; URL pública do bucket | recusado |
   | MA, MB | ler notificações de mediador de outro escritório | 0 linhas |
   | C1 | criar notificações de mediador | recusado |
   | Servidor | criar notificação ao enviar (1 por mediador com concessão ativa) | permitido |

   - Dado qualquer linha, Então o resultado coincide; uma divergência bloqueia o fecho. A política em `storage.objects` usa a mesma regra de concessão ativa das tabelas. Após retirada de C1, MA obtém 0 acessos no pedido seguinte.

## Fora de âmbito

- Revisão do mediador, extração por IA, ficha, PDF e Excel (004).
- Ecrã de gestão do arquivo (validade, avisos, "onde é usado" em detalhe).
- Compressão de PDF (ver decisão 1), recorte e endireitamento de fotos, validação de conteúdo (é um CC?), duplicados, antivírus.
- Pré-visualização de PDF dentro da app (abre-se/descarrega-se); miniaturas de imagens só se baratas.
- Enviar pedido incompleto, "Não tenho este documento", comentar um item, pedir mais prazo.
- Estruturar dados (morada, datas); várias pessoas num pedido.
- Email e push ao mediador (só sino e etiqueta); lembretes.
- Pedidos iniciados pelo cliente (005). Clientes reais antes do parecer jurídico.

## Estados a cobrir

| Estado | Comportamento |
| --- | --- |
| Vazio | Item Documento sem ficheiros: "Por enviar" com "Escolher ficheiro" e "Tirar foto". Arquivo sem documento sugerido: sem sugestão. Mediador, pedido sem respostas: "Ainda sem respostas". |
| A carregar | Skeleton na lista de itens; por ficheiro: "A comprimir", "A enviar n%", "Enviado"; "Enviar ao escritório" com indicador e bloqueado durante o envio; URL assinada: "A preparar". |
| Erro | PT-PT formal, sem termos técnicos, com "Tentar novamente", sem perder o resto das respostas: formato, tamanho (2.1, 2.6, 2.8), HEIC ilegível (2.7), falha de upload por ficheiro, falha de envio (nada muda), concessão retirada a meio ("Este escritório já não tem acesso"), pedido já enviado entretanto, URL expirada ("Abrir de novo"), quota de armazenamento/servidor indisponível. |
| Offline | Aviso visível; carregar, remover, usar do arquivo e "Enviar" bloqueados; o texto escrito mantém-se no ecrã e grava ao voltar a ligação; uploads em curso que falham ficam "Falhou", nunca "Enviado"; nunca mostrar como enviado o que o servidor não confirmou. |
| Sem permissão | Pedido de outro cliente ou escritório sem concessão: "Sem acesso", sem revelar existência; mediador em pedido na etapa 1: sem ficheiros; permissão de câmara negada: mensagem com "Escolher ficheiro" como alternativa. |
| Conteúdo longo | Nomes de ficheiro truncados com reticências (completo ao abrir); item com 5 ficheiros e notas longas com quebra de linha; pedido com muitos itens com scroll e botão "Enviar" sempre visível; arquivo e notificações paginados. |
| Responsivo | Telemóvel, tablet e desktop: "Tirar foto" só em dispositivos com câmara (no desktop, "Escolher ficheiro"); arrastar e largar no desktop; todas as ações usáveis nos três tamanhos. |

## Dados e permissões

| Dado | Lido por | Escrito por | Regra (RLS) | Novo? |
| --- | --- | --- | --- | --- |
| Ficheiro no Storage (bucket privado, UE) | Cliente titular; mediadores do escritório destinatário com concessão ativa, só com o pedido na etapa 2+ | Cliente titular, em pedido seu na etapa 1; tipos PDF/JPEG/PNG, máx. 10 MB (limites do bucket); caminho só com identificadores | Política em `storage.objects` alinhada com a concessão ativa; sem listagem pública nem URL pública; leitura só por URL assinada de 60 s; admin nunca | Novo |
| Metadados do ficheiro (cliente, nome original, tipo, tamanho, data, item de catálogo) | Idem ficheiro | Cliente (via servidor, após upload confirmado) | Igual ao ficheiro; sem UPDATE de mediador | Novo |
| Resposta (texto de Dado; ligação item-ficheiro) | Cliente; mediador com concessão ativa e etapa 2+ (texto) | Cliente, só na etapa 1 | Rascunho invisível ao mediador; congelada na etapa 2 | Novo |
| Arquivo do cliente (ficheiros reutilizáveis) | Só o cliente | Cliente (adicionar, usar, apagar) | Mediador só vê ficheiros ligados a pedidos enviados ao seu escritório | Novo |
| Envio do pedido (etapa 1 para 2) | Cliente; mediador | Só função de servidor, valida tudo | Cliente não altera a etapa diretamente | Alteração |
| Notificação ao mediador | Só o mediador destinatário | Só servidor | 0 linhas para cliente, admin e outro escritório; sem DELETE | Alteração |
| Auditoria de envio e de apagar documento | Mediadores do escritório; cliente (o seu) | Só servidor | Só INSERT | Novo |
| Contagem de ficheiros e bytes | Admin | n/a | Só agregado, sem dados pessoais | Novo |
| Email do pedido | Cliente | Função da 002 | Passa a sair (Brevo, domínio) | Alteração |

## Decisões em aberto

As 6 do `01-business.md` estão decididas (gate 1, 29/11: todas A; compressão no cliente acrescentada). Novas:

| Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- |
| 1. Compressão de PDF | Não comprimir; limite 10 MB e aviso (2.8). Simples, sem risco de estragar o documento; digitalizações grandes são recusadas | Comprimir no cliente (rasterizar páginas em JPEG): poupa muito, mas perde texto pesquisável (a 004 pode precisar dele) e é pesado no telemóvel | Comprimir no servidor (função): não depende do dispositivo, mas custa execução e trata o conteúdo na 003 | A. Rever com a métrica de falhas e o consumo do Storage; se necessário, C na 004 |
| 2. Apagar do arquivo um documento já enviado | Bloquear até o pedido fechar: protege o mediador mas contraria o RGPD | Apagar tudo e marcar o item "Removido pelo cliente" (4.3); o que o mediador já descarregou é do jurista | Só desligar o cliente do ficheiro (arquivo oculto) e o escritório mantém cópia | B. Direito ao apagamento; leva ao jurista a questão das cópias descarregadas |
| 3. HEIC no navegador | Converter no cliente em todos os navegadores; recusa com mensagem se falhar (2.7) | Aceitar HEIC no servidor e converter lá | Pedir só JPG/PNG e orientar o iPhone para "Mais compatível" | A. A validar pelo flutter-dev num iPhone real; C como plano B se a conversão falhar |
| 4. Limite total por cliente | Sem limite total (só por ficheiro e item) | 50 MB por pedido e 200 MB por cliente, com mensagem | Só aviso ao admin por contagem | B. Protege o plano gratuito de 1 GB (com 2 MB por foto, ~25 000 fotos, mas PDFs de 10 MB pesam) |
| 5. Duração da URL assinada | 60 s | 5 min | 15 min | A. Curta limita o risco após retirada; "Abrir de novo" gera outra |
