# 01 Negócio: 007 Apagar a conta

> Aviso: as obrigações legais abaixo são hipóteses de trabalho vindas de `docs/business/research/08-juridico.md` (perguntas 5, 6, 7 e 18), não conclusões. O que depende do parecer está marcado **[parecer]**.

**Objetivo de negócio:** o cliente apaga a sua conta e os seus dados sozinho, sem pedir a ninguém, para a plataforma poder abrir o registo a pessoas reais cumprindo o direito ao apagamento (RGPD, art. 17.º). É condição de lançamento, não uma funcionalidade comercial: decidida a 03/12 ("feature própria, obrigatória antes de abrir o registo a pessoas reais") e repetida no `STATUS.md`.

**Métrica de sucesso:**
- 100% dos pedidos de apagamento concluídos dentro do prazo prometido (sem intervenção manual) nos primeiros 3 meses; 0 pedidos pendentes além do prazo legal de 1 mês.
- 0 tabelas ou ficheiros com dados do cliente sem tratamento definido (verificado por teste automático a cada feature nova).
- Secundária: percentagem de pedidos cancelados na carência (se for alta, o fluxo está a ser acionado por engano ou por falta de alternativas, como "retirar só o acesso a um escritório").

**Valor:**
- Para o cliente: confiança para criar conta e guardar documentos (incluindo saúde) com a certeza de que sai quando quiser.
- Para a plataforma: remove o bloqueio de lançamento, reduz pedidos manuais de apagamento ao Henrique (o admin não vê dados, por isso manual não escala) e dá resposta direta à pergunta 18 do briefing (apagamento, retenção do resumo não escolhido).
- Para os escritórios: regra clara do que acontece quando o cliente sai, em vez de dados órfãos.

**Obrigações legais conhecidas (hipóteses até ao parecer):**
- Apagar sem demora injustificada e no máximo em 1 mês (RGPD art. 12.º e 17.º), com confirmação ao titular.
- Informar o titular, antes, do que será apagado e do que fica (art. 13.º e 17.º, n.º 3).
- Poder provar o consentimento e a aceitação do aviso de privacidade (art. 7.º, n.º 1): conservar o registo mínimo, sem o conteúdo.
- Manter a auditoria de segurança (quem acedeu a quê) sem dados pessoais legíveis.

**Dependem do parecer jurídico:**
- Se o apagamento prevalece sobre deveres de conservação do mediador (Lei 7/2019, branqueamento de capitais, fiscais) para pedidos já em análise ou enviados às seguradoras (perguntas 5 e 6).
- Responsabilidade por cópias já descarregadas ou exportadas pelo escritório e o texto que o cliente vê sobre isso (pergunta 7).
- Prazo de conservação da prova de consentimento e da auditoria.
- Papel da plataforma sobre o resumo do pedido público (responsável do tratamento, pergunta 18) e prazo de retenção de ofertas não escolhidas.
- Se o escritório deve ser informado de que a conta foi apagada e com que texto.

**Versão mínima que prova valor:** o cliente pede, confirma, tem uma carência com cancelamento, e ao fim dela os dados dele desaparecem e os escritórios perdem o acesso; email de confirmação e registo de auditoria sem dados pessoais. Fase 007a.

**Cortar ou adiar:** apagar contas de mediador e de admin (fase 007b, só se for decidido); exportar os meus dados (portabilidade, art. 20.º); apagamento parcial (só retirar um escritório já existe na 001); painel de admin com pedidos de apagamento; reativação depois da carência.

**Riscos:**
- Legais: apagar demais (o mediador perde prova que a lei o obriga a manter) ou de menos (dados que o cliente julga apagados). Mitigação: decisões marcadas **[parecer]**, texto de consequências versionado como o consentimento, conservação por defeito mínima.
- Técnicos: quase todas as tabelas ligam ao perfil com `on delete restrict` e as auditorias são imutáveis por trigger; apagar mal deixa linhas órfãs ou falha a meio. Mitigação: uma função de servidor atómica e idempotente, e um teste que falha quando aparece uma tabela nova sem tratamento (as features 006b e 006c acrescentam tabelas).
- Confiança: pedido feito por engano ou por quem roubou a sessão. Mitigação: confirmação forte, carência e email com cancelamento.
- Suporte: sem email transacional (Brevo e domínio por fechar, ver `PENDENTES-HENRIQUE.md`) não há confirmação nem cancelamento por email: dependência de arranque.
- Custo: baixo (uma função, um ecrã, uma tarefa agendada), mas a tarefa agendada ainda não existe no projeto (a 006c também a precisa).

**Veredicto:** avançar. Obrigatória e pequena; em duas fases (007a cliente, 007b mediador/admin só se decidido).
