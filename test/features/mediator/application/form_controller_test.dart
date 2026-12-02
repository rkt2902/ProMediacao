// Tarefa 3 da 004a: ficha (origens, candidatos, conflitos, confirmar,
// "Por guardar" sem ligação), revisão final ("Confirmar todos os lidos" sem
// OCR de foto), exportação e regras de leitura.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/mediator/application/form_controller.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../requests/fake_requests_repository.dart';
import '../../requests/fake_responses_repository.dart';
import 'fake_review_repositories.dart';

const _rid = FakeResponsesRepository.requestId;

RequestDetail _detail(RequestStage stage) => RequestDetail(
  id: _rid,
  clientId: 'c-rui',
  clientName: 'Rui Teixeira Lopes',
  officeId: 'o1',
  officeName: 'Ribeira Seguros',
  typeCode: 'multirriscos_habitacao',
  typeName: 'Multirriscos Habitação',
  origin: RequestOrigin.mediador,
  stage: stage,
  allowPolicyConditions: true,
  createdAt: DateTime.utc(2026, 11, 27),
  accessWithdrawn: false,
  items: const [],
);

FormCandidate _cand(
  String id,
  String value, {
  bool valid = true,
  String file = 'f-verso',
}) => FormCandidate(
  id: id,
  value: value,
  origin: FieldOrigin.documento,
  isValid: valid,
  sourceMethod: SourceMethod.ocrMrz,
  sourceFileId: file,
  page: 1,
);

List<FormFieldRow> _fields() => [
  formField(
    'tomador.nome_completo',
    position: 101,
    required: true,
    value: 'Maria do Carmo Figueiredo',
    origin: FieldOrigin.documento,
    method: SourceMethod.ocrMrz,
    fileId: 'f-verso',
    docType: 'cc_verso',
  ),
  formField(
    'tomador.nif',
    position: 104,
    required: true,
    validator: 'nif',
    candidates: [_cand('c-nif', '213456780', valid: false)],
  ),
  formField(
    'tomador.data_nascimento',
    position: 105,
    required: true,
    validator: 'date',
    inConflict: true,
    candidates: [
      _cand('c-n1', '14/03/1958'),
      _cand('c-n2', '14/08/1958', file: 'f-frente'),
    ],
  ),
  formField(
    'tomador.morada',
    position: 106,
    required: true,
    value: 'Rua das Flores, 12',
    origin: FieldOrigin.cliente,
    method: SourceMethod.client,
  ),
  formField(
    'tomador.email',
    position: 111,
    validator: 'email',
    value: 'maria@exemplo.pt',
    origin: FieldOrigin.cliente,
    method: SourceMethod.client,
  ),
  formField(
    'seguro.data_inicio_pretendida',
    block: FormBlock.seguro,
    position: 201,
    validator: 'date',
  ),
  formField(
    'apolice.seguradora',
    block: FormBlock.seguro,
    position: 211,
    value: 'Fidelidade',
    origin: FieldOrigin.documento,
    method: SourceMethod.pdfText,
    fileId: 'f-cp',
    docType: 'condicoes_particulares',
  ),
  formField(
    'veiculo.matricula',
    block: FormBlock.especificos,
    position: 301,
    required: true,
    validator: 'matricula',
    value: 'AA-12-BC',
    origin: FieldOrigin.documento,
    method: SourceMethod.ocrPhoto,
    fileId: 'f-dua',
    docType: 'dua',
  ),
];

class _Env {
  _Env({RequestStage stage = RequestStage.inReview}) {
    requests.details[_rid] = _detail(stage);
    c = FormController(
      requestId: _rid,
      requests: requests,
      responses: responses,
      form: form,
      rules: rules,
      connectivity: connectivity,
      saveDelay: const Duration(milliseconds: 20),
    );
  }

  final requests = FakeRequestsRepository();
  final responses = FakeResponsesRepository();
  final form = FakeFormRepository(
    fields: _fields(),
    statusRow: const FormStatus(
      stage: 3,
      requiredTotal: 5,
      readUnconfirmed: 3,
      unresolvedCount: 4,
      itemsTotal: 4,
      itemsAccepted: 4,
    ),
  );
  final rules = FakeInsurerRulesRepository();
  final connectivity = AppConnectivity();
  late final FormController c;

  void dispose() {
    c.dispose();
    connectivity.dispose();
  }
}

Future<void> _wait([int ms = 60]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late _Env env;

  tearDown(() => env.dispose());

  test('carga: estados por campo e "O que falta"', () async {
    env = _Env();
    await env.c.start();
    expect(env.c.load, FormLoad.ready);
    final c = env.c;
    expect(c.field('tomador.nome_completo')!.state, FieldState.readToConfirm);
    expect(c.field('tomador.nif')!.state, FieldState.invalidCandidate);
    expect(c.field('tomador.data_nascimento')!.state, FieldState.conflict);
    expect(c.field('tomador.morada')!.state, FieldState.clientToConfirm);
    expect(c.field('seguro.data_inicio_pretendida')!.state, FieldState.empty);
    final kinds = [for (final m in c.whatsMissing) m.kind];
    expect(kinds.first, MissingKind.readToConfirm);
    expect(c.whatsMissing.first.count, 3);
    expect(
      kinds,
      containsAll([
        MissingKind.conflict,
        MissingKind.invalidCandidate,
        MissingKind.clientToConfirm,
      ]),
    );
    expect(c.requiredOf(FormBlock.tomador), (confirmed: 0, total: 4));
    expect(c.exportBlock, ExportBlock.readUnconfirmed);
    expect(c.complete, isFalse);
  });

  test('contagens separadas: campos lidos e coberturas lidas (P1.4)', () async {
    env = _Env();
    env.form.coverageRows = const [
      FormCoverage(
        id: 'k1',
        canonicalKey: 'incendio',
        capital: '185000,00',
        origin: FieldOrigin.documento,
        status: CoverageStatus.aConfirmar,
      ),
      FormCoverage(
        id: 'k2',
        canonicalKey: 'furto',
        origin: FieldOrigin.documento,
        status: CoverageStatus.aConfirmar,
      ),
    ];
    await env.c.start();
    // O servidor junta tudo em `read_unconfirmed` (3): 1 campo + 2 coberturas.
    expect(env.c.coveragesToConfirm, 2);
    expect(env.c.readFieldsToConfirm, 1);
    final points = env.c.whatsMissing;
    expect(points.first.kind, MissingKind.readToConfirm);
    expect(points.first.count, 1);
    expect(points[1].kind, MissingKind.coverageReadToConfirm);
    expect(points[1].count, 2);
    // A exportação continua bloqueada pela soma.
    expect(env.c.exportBlock, ExportBlock.readUnconfirmed);
  });

  test('escrever guarda-se sozinho depois de 1 s (3.2)', () async {
    env = _Env();
    await env.c.start();
    env.c.edit('tomador.nif', '21345');
    env.c.edit('tomador.nif', '213456789');
    expect(env.c.saveStateOf('tomador.nif').phase, FieldSavePhase.editing);
    expect(env.c.textOf('tomador.nif'), '213456789');
    await _wait();
    expect(env.form.count('saveField'), 1);
    expect(env.form.savedFields['tomador.nif'], '213456789');
    final s = env.c.saveStateOf('tomador.nif');
    expect(s.phase, FieldSavePhase.saved);
    expect(s.savedAt, env.form.clock);
    final f = env.c.field('tomador.nif')!;
    expect(f.origin, FieldOrigin.mediador);
    expect(f.state, FieldState.confirmed);
    expect(env.c.hasUnsaved, isFalse);
  });

  test('sem ligação: "Por guardar" e grava quando a ligação volta', () async {
    env = _Env();
    await env.c.start();
    env.connectivity.reportNetworkFailure();
    env.c.edit('tomador.morada', 'Rua Nova, 1');
    await _wait();
    expect(env.c.saveStateOf('tomador.morada').phase, FieldSavePhase.pending);
    expect(env.form.count('saveField'), 0);
    expect(env.c.canConfirm, isFalse);
    expect(env.c.exportBlock, ExportBlock.unavailable);
    env.connectivity.reportReachable();
    await _wait();
    expect(env.c.saveStateOf('tomador.morada').phase, FieldSavePhase.saved);
    expect(env.form.savedFields['tomador.morada'], 'Rua Nova, 1');
  });

  test('a gravação falha por rede: fica "Por guardar" com o texto', () async {
    env = _Env();
    await env.c.start();
    env.form.failNext['saveField'] = const ReviewFailure(
      ReviewFailureKind.network,
    );
    env.c.edit('tomador.morada', 'Rua Nova, 2');
    await _wait();
    expect(env.c.saveStateOf('tomador.morada').phase, FieldSavePhase.pending);
    expect(env.c.textOf('tomador.morada'), 'Rua Nova, 2');
    expect(env.connectivity.online, isFalse);
  });

  test('acima do máximo não se grava; formato ao sair do campo', () async {
    env = _Env();
    await env.c.start();
    env.c.edit('tomador.morada', 'x' * 501);
    expect(env.c.saveStateOf('tomador.morada').phase, FieldSavePhase.failed);
    expect(
      env.c.saveStateOf('tomador.morada').failure?.kind,
      ReviewFailureKind.valueTooLong,
    );
    await _wait();
    expect(env.form.count('saveField'), 0);

    env.c.edit('tomador.nif', '123456788');
    expect(env.c.formatError('tomador.nif'), isFalse);
    await env.c.blur('tomador.nif');
    expect(env.c.formatError('tomador.nif'), isTrue);
    expect(env.form.savedFields['tomador.nif'], '123456788');
  });

  test('confirmar um campo do cliente; valor mudado recarrega', () async {
    env = _Env();
    await env.c.start();
    expect(await env.c.confirm('tomador.morada'), isNull);
    expect(env.c.field('tomador.morada')!.state, FieldState.confirmed);

    env.form.fields = [
      for (final f in env.form.fields)
        f.fieldKey == 'tomador.email'
            ? formField(
                'tomador.email',
                position: 111,
                value: 'outro@exemplo.pt',
                origin: FieldOrigin.cliente,
                method: SourceMethod.client,
              )
            : f,
    ];
    final f = await env.c.confirm('tomador.email');
    expect(f?.kind, ReviewFailureKind.fieldChanged);
    expect(env.c.field('tomador.email')!.value, 'outro@exemplo.pt');
  });

  test('conflito: escolher um valor confirma (3.8)', () async {
    env = _Env();
    await env.c.start();
    expect(await env.c.choose('tomador.data_nascimento', 'c-n1'), isNull);
    final f = env.c.field('tomador.data_nascimento')!;
    expect(f.state, FieldState.confirmed);
    expect(f.value, '14/03/1958');
    expect(f.chosen, isTrue);
    final bad = await env.c.choose('tomador.nif', 'c-nif');
    expect(bad?.kind, ReviewFailureKind.invalidCandidate);
  });

  test('"Confirmar todos (n)" do bloco: só os do cliente (3.3)', () async {
    env = _Env();
    await env.c.start();
    expect(
      [for (final f in env.c.clientConfirmable(FormBlock.tomador)) f.fieldKey],
      ['tomador.morada', 'tomador.email'],
    );
    final r = await env.c.confirmBlock(FormBlock.tomador);
    expect(r?.confirmed, 2);
    expect(env.form.lastBulk!.keys, ['tomador.morada', 'tomador.email']);
    expect(env.c.field('tomador.nome_completo')!.isConfirmed, isFalse);
  });

  test(
    'revisão final: grupos por documento e "Para completar à mão"',
    () async {
      env = _Env();
      await env.c.start();
      final groups = env.c.finalReviewGroups;
      expect(
        [for (final g in groups) g.fileId],
        ['f-verso', 'f-cp', 'f-dua', null],
      );
      expect(
        [for (final f in groups.first.fields) f.fieldKey],
        ['tomador.nome_completo', 'tomador.data_nascimento'],
      );
      expect(groups.last.fields.single.fieldKey, 'tomador.nif');
      expect(env.c.hasFinalReview, isTrue);
      expect(env.c.readExcludedConflicts, 1);
      expect(env.c.readExcludedOcrPhoto, 1);
      expect(env.c.readProgress, (confirmed: 0, total: 4));
    },
  );

  test('"Confirmar todos os lidos" exclui conflitos e OCR de foto', () async {
    env = _Env();
    await env.c.start();
    expect(
      [for (final f in env.c.bulkReadConfirmable) f.fieldKey],
      ['tomador.nome_completo', 'apolice.seguradora'],
    );
    final r = await env.c.confirmAllRead();
    expect(r?.confirmed, 2);
    expect(env.c.field('veiculo.matricula')!.isConfirmed, isFalse);

    // A matrícula do DUA em foto confirma-se uma a uma (4.25).
    expect(await env.c.confirm('veiculo.matricula'), isNull);
    expect(env.form.count('confirmField'), 1);
  });

  test(
    'exportação: bloqueada com lidos; regista antes de descarregar',
    () async {
      env = _Env();
      await env.c.start();
      final blocked = await env.c.registerExport(ExportFormat.pdf);
      expect(blocked?.kind, ReviewFailureKind.unconfirmedReadFields);
      expect(env.form.count('registerExport'), 0);

      env.form.statusRow = const FormStatus(stage: 3, unresolvedCount: 1);
      await env.c.refresh();
      expect(env.c.exportBlock, ExportBlock.none);
      expect(env.c.unresolvedCount, 1);
      env.c.beginExport(ExportFormat.pdf);
      expect(env.c.exporting, ExportFormat.pdf);
      expect(await env.c.registerExport(ExportFormat.pdf), isNull);
      expect(env.c.exporting, isNull);
      expect(env.c.lastExport?.unresolvedCount, 1);
      expect(env.c.exports.single.format, ExportFormat.pdf);

      // A ficha mudou entretanto: o servidor recusa e a vista recarrega.
      env.form.statusRow = const FormStatus(stage: 3, unresolvedCount: 2);
      final changed = await env.c.registerExport(ExportFormat.xlsx);
      expect(changed?.kind, ReviewFailureKind.formChanged);
      expect(env.c.unresolvedCount, 2);
    },
  );

  test(
    'concessão retirada a meio: "Sem acesso" e o rascunho perde-se',
    () async {
      env = _Env();
      await env.c.start();
      env.c.edit('tomador.morada', 'Rua X');
      env.form.failNext['saveField'] = const ReviewFailure(
        ReviewFailureKind.requestNotFound,
      );
      await env.c.flush('tomador.morada');
      expect(env.c.load, FormLoad.noAccess);
      expect(env.c.hasUnsaved, isFalse);
    },
  );

  test('etapa 1 não tem ficha; etapa 4 só leitura', () async {
    env = _Env(stage: RequestStage.created);
    await env.c.start();
    expect(env.c.load, FormLoad.noAccess);
    env.dispose();
    env = _Env(stage: RequestStage.sentToInsurers);
    await env.c.start();
    expect(env.c.editable, isFalse);
    env.c.edit('tomador.morada', 'Rua Y');
    expect(env.c.textOf('tomador.morada'), 'Rua das Flores, 12');
  });

  test('regras: só rótulos e só com a seguradora conhecida (D5)', () async {
    env = _Env();
    await env.c.start();
    await _wait(10);
    expect(env.c.insurerKey, 'fidelidade');
    final bad = await env.c.saveRule(
      sourceLabel: '312,40 €',
      targetKind: 'campo',
      targetKey: 'apolice.premio',
    );
    expect(bad?.kind, ReviewFailureKind.labelLooksLikeValue);
    expect(env.rules.count('create'), 0);
    expect(
      await env.c.saveRule(
        sourceLabel: 'Prémio Total',
        targetKind: 'campo',
        targetKey: 'apolice.premio',
      ),
      isNull,
    );
    expect(env.c.rulesInUse.single.sourceLabel, 'Prémio Total');
    expect(await env.c.deleteRule('rule1'), isNull);
    expect(env.c.rulesInUse, isEmpty);
  });

  test('coberturas: associar, ignorar e acrescentar', () async {
    env = _Env();
    await env.c.start();
    await env.c.confirmCoverage('cov1', canonicalKey: 'fenomenos_sismicos');
    await env.c.ignoreCoverage('cov2');
    await env.c.addCoverage(canonicalKey: 'danos_eletricos', capital: '1000');
    expect(
      env.form.calls,
      containsAll([
        'saveCoverage:confirmar',
        'saveCoverage:ignorar',
        'saveCoverage:acrescentar',
      ]),
    );
  });
}
