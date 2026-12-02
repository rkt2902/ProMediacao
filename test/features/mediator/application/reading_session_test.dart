// Tarefa 3 da 004a: leitura dos documentos no navegador do mediador e
// gravação com save_document_reading (4.1 a 4.25, 004a2), texto do cliente
// para a ficha (3.5) e as regras puras do payload.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/mediator/application/reading_payload.dart';
import 'package:promediacao/features/mediator/application/reading_session.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/requests/data/file_bytes_loader.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../../requests/fake_extraction_engine.dart';
import '../../requests/fake_requests_repository.dart';
import '../../requests/fake_responses_repository.dart';
import 'fake_review_repositories.dart';

const _rid = FakeResponsesRepository.requestId;

ResponseFile _file(String id, String name, String mime, {bool sent = true}) =>
    ResponseFile(
      linkId: 'l-$id',
      fileId: id,
      name: name,
      mimeType: mime,
      sizeBytes: 1000,
      addedAt: DateTime.utc(2026, 11, 29, 11, 5),
      fromArchive: false,
      storagePath: 'u/$id',
      sent: sent,
    );

ResponseRow _doc(
  String id,
  int pos,
  String label,
  List<ResponseFile> files, {
  ItemResponseState state = ItemResponseState.answered,
}) => ResponseRow(
  kind: ResponseRowKind.item,
  requestItemId: id,
  position: pos,
  itemKind: ItemKind.document,
  label: label,
  state: state,
  files: files,
);

ResponseRow _data(String id, int pos, String label, String text) => ResponseRow(
  kind: ResponseRowKind.item,
  requestItemId: id,
  position: pos,
  itemKind: ItemKind.data,
  label: label,
  state: ItemResponseState.answered,
  textValue: text,
  files: const [],
);

RequestDetail _detail(RequestStage stage) => RequestDetail(
  id: _rid,
  clientId: 'c-maria',
  clientName: 'Maria do Carmo Figueiredo',
  officeId: 'o1',
  officeName: 'Ribeira Seguros',
  typeCode: 'automovel',
  typeName: 'Automóvel',
  origin: RequestOrigin.mediador,
  stage: stage,
  allowPolicyConditions: false,
  createdAt: DateTime.utc(2026, 11, 27),
  accessWithdrawn: false,
  items: const [],
);

class _Loader implements FileBytesLoader {
  final List<String> loaded = [];
  ResponseFailure? failNext;

  @override
  Future<Uint8List> load(String fileId) async {
    loaded.add(fileId);
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
    return Uint8List.fromList([1, 2, 3]);
  }
}

DocumentReading _ccReading() => DocumentReading(
  result: ReadingResult(
    docType: 'cc_verso',
    status: ReadingStatus.lido,
    method: ReadMethod.ocrMrz,
    warnings: const ['conflito:tomador.nome_completo'],
    fields: const [
      // O motor manda primeiro o da MRZ; a app põe primeiro o com acentos.
      ExtractedField(
        key: 'tomador.nome_completo',
        value: 'MARIA DO CARMO FIGUEIREDO',
        method: ReadMethod.ocrMrz,
      ),
      ExtractedField(
        key: 'tomador.nome_completo',
        value: 'Maria do Carmo Figueirêdo',
        method: ReadMethod.ocrMrz,
      ),
      ExtractedField(
        key: 'tomador.nif',
        value: '213456789',
        method: ReadMethod.ocrMrz,
        validator: 'nif',
      ),
    ],
  ),
  kind: FileKind.image,
);

class _Env {
  _Env({RequestStage stage = RequestStage.documentsSent}) {
    requests.details[_rid] = _detail(stage);
    responses.rows = [
      _doc('i-cc', 1, 'Dados do tomador (Cartão de Cidadão)', [
        _file('f-cc', 'CC verso.jpg', FileMime.jpeg),
      ]),
      _data('i-morada', 2, 'Morada', 'Rua das Flores, 12, Porto'),
      _doc('i-carta', 3, 'Carta de condução', [
        _file('f-carta', 'carta.pdf', FileMime.pdf),
      ]),
      _doc('i-exames', 4, 'Exames e relatórios médicos (se aplicável)', [
        _file('f-exame', 'exame.pdf', FileMime.pdf),
      ]),
      _doc('i-dua', 5, 'Documento Único Automóvel (DUA / livrete)', [
        _file('f-dua', 'dua.pdf', FileMime.pdf),
      ]),
    ];
    form.fields = [
      formField('tomador.nome_completo', position: 101, label: 'Nome completo'),
      formField('tomador.nif', position: 104, label: 'NIF'),
      formField(
        'tomador.data_nascimento',
        position: 105,
        label: 'Data de nascimento',
        value: '14/03/1958',
      ),
      formField('tomador.morada', position: 106, label: 'Morada'),
    ];
    form.readingRows = [
      const FileReadingRow(
        fileId: 'f-dua',
        status: ReadingOutcome.lido,
        fieldCount: 4,
      ),
    ];
    engine.readings['f-cc'] = _ccReading();
    session = ReadingSession(
      requestId: _rid,
      requests: requests,
      responses: responses,
      form: form,
      rules: rules,
      loader: loader,
      engine: engine,
      connectivity: connectivity,
    );
  }

  final requests = FakeRequestsRepository();
  final responses = FakeResponsesRepository();
  final form = FakeFormRepository();
  final rules = FakeInsurerRulesRepository();
  final loader = _Loader();
  final engine = FakeExtractionEngine();
  final connectivity = AppConnectivity();
  late final ReadingSession session;

  void dispose() {
    session.dispose();
    connectivity.dispose();
  }
}

Future<void> _settle([int rounds = 20]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('sessão de leitura', () {
    late _Env env;

    tearDown(() => env.dispose());

    test('lê o que falta, nunca a saúde, e grava cada leitura', () async {
      env = _Env();
      await env.session.start();
      await _settle();
      // Saúde nunca chega ao motor; o DUA já estava lido (4.7).
      expect(env.loader.loaded, unorderedEquals(['f-cc', 'f-carta']));
      expect(env.session.stateOf('f-exame')!.phase, FileReadPhase.health);
      expect(env.session.stateOf('f-dua')!.phase, FileReadPhase.read);
      expect(env.session.stateOf('f-dua')!.fieldCount, 4);
      final cc = env.session.stateOf('f-cc')!;
      expect(cc.phase, FileReadPhase.read);
      expect(cc.fieldCount, 2);
      expect(cc.docType, 'cc_verso');
      // Tipo não reconhecido: sem leitura (4.24), sem campos no payload.
      expect(env.session.stateOf('f-carta')!.phase, FileReadPhase.noReading);
      expect(env.form.savedReadings['f-carta']!['fields'], isEmpty);
      expect(env.session.readingCount, 0);
      expect(env.session.revision, greaterThan(0));

      // Opções: tipo do item, tipo de seguro e data de nascimento.
      final opt = env.engine.readOptions.firstWhere(
        (o) => o.hint == DocFamily.cc,
      );
      expect(opt.insuranceTypeCode, 'automovel');
      expect(opt.birthDate, '14/03/1958');
      expect(opt.healthItem, isFalse);
    });

    test('a mesma chave duas vezes: o valor com acentos primeiro', () async {
      env = _Env();
      await env.session.start();
      await _settle();
      final fields = env.form.savedReadings['f-cc']!['fields']! as List;
      final names = [
        for (final f in fields)
          if ((f as Map)['key'] == 'tomador.nome_completo') f['value'],
      ];
      // O cruzamento harmoniza valores equivalentes (crossCheck) e o
      // preferido, com acentos, vai primeiro: o servidor guarda um só.
      expect(names, hasLength(2));
      expect(names.first, 'Maria do Carmo Figueirêdo');
      expect(names.toSet(), {'Maria do Carmo Figueirêdo'});
      expect(env.form.savedReadings['f-cc']!['method'], 'ocr_mrz');
    });

    test('texto do cliente para a ficha (3.5)', () async {
      env = _Env();
      await env.session.start();
      await _settle();
      final map = env.form.copied.single;
      expect(map.single.itemId, 'i-morada');
      expect(map.single.fieldKey, 'tomador.morada');
    });

    test('chave recusada: grava sem ela', () async {
      env = _Env();
      env.form.failNext['saveDocumentReading'] = const ReviewFailure(
        ReviewFailureKind.invalidField,
        key: 'tomador.nif',
      );
      // Só o CC por ler, para a falha cair nele.
      env.responses.rows = [env.responses.rows.first];
      await env.session.start();
      await _settle();
      final keys = [
        for (final f in env.form.savedReadings['f-cc']!['fields']! as List)
          (f as Map)['key'],
      ];
      expect(keys, isNot(contains('tomador.nif')));
      expect(env.session.stateOf('f-cc')!.phase, FileReadPhase.read);
    });

    test('sem ligação ao gravar: "por gravar" e grava quando volta', () async {
      env = _Env();
      env.responses.rows = [env.responses.rows.first];
      env.form.failNext['saveDocumentReading'] = const ReviewFailure(
        ReviewFailureKind.network,
      );
      await env.session.start();
      await _settle();
      expect(env.session.stateOf('f-cc')!.phase, FileReadPhase.pendingSave);
      expect(env.session.isReading, isTrue);
      env.connectivity.reportReachable();
      await _settle();
      expect(env.session.stateOf('f-cc')!.phase, FileReadPhase.read);
    });

    test('descarregar falha por rede: espera pela ligação', () async {
      env = _Env();
      env.responses.rows = [env.responses.rows.first];
      env.loader.failNext = const ResponseFailure(ResponseFailureKind.network);
      await env.session.start();
      await _settle();
      expect(env.session.stateOf('f-cc')!.phase, FileReadPhase.waiting);
      env.connectivity.reportReachable();
      await _settle();
      expect(env.session.stateOf('f-cc')!.phase, FileReadPhase.read);
    });

    test('"Ler de novo" ignora a cache', () async {
      env = _Env();
      await env.session.start();
      await _settle();
      await env.session.readAgain('f-dua');
      await _settle();
      expect(env.engine.calls, contains('read:f-dua:refresh'));
      expect(env.form.savedReadings.containsKey('f-dua'), isTrue);
    });

    test('foto do CC sem a faixa MRZ: "Foto ilegível" (4.20)', () async {
      env = _Env();
      env.responses.rows = [env.responses.rows.first];
      env.engine.readings['f-cc'] = DocumentReading(
        result: ReadingResult(
          docType: 'cc_verso',
          status: ReadingStatus.ilegivel,
          warnings: const ['mrz_ilegivel'],
        ),
        kind: FileKind.image,
      );
      await env.session.start();
      await _settle();
      final s = env.session.stateOf('f-cc')!;
      expect(s.phase, FileReadPhase.illegible);
      expect(s.mrzUnreadable, isTrue);
    });

    test('etapa 4: só mostra o que está guardado, não lê', () async {
      env = _Env(stage: RequestStage.sentToInsurers);
      await env.session.start();
      await _settle();
      expect(env.loader.loaded, isEmpty);
      expect(env.form.copied, isEmpty);
      expect(env.session.stateOf('f-dua')!.phase, FileReadPhase.read);
    });

    test('sem acesso: para de ler', () async {
      env = _Env();
      env.requests.details.clear();
      await env.session.start();
      expect(env.session.noAccess, isTrue);
    });

    test('fechar liberta o motor (4.22)', () async {
      env = _Env();
      await env.session.start();
      await _settle();
      expect(await env.session.fileBytes('f-cc'), isNotNull);
      expect(await env.session.pdfPage('f-dua', 1), isNotNull);
      env.session.dispose();
      expect(env.engine.disposed, isTrue);
      env = _Env(); // o tearDown descarta este
    });
  });

  group('hub', () {
    test('partilha a sessão e liberta-a depois do último ecrã', () async {
      final made = <String>[];
      final disposed = <String>[];
      final requests = FakeRequestsRepository();
      final connectivity = AppConnectivity();
      final hub = ReadingHub((rid) {
        made.add(rid);
        final s = ReadingSession(
          requestId: rid,
          requests: requests,
          responses: FakeResponsesRepository(),
          form: FakeFormRepository(),
          rules: FakeInsurerRulesRepository(),
          loader: _Loader(),
          engine: FakeExtractionEngine(),
          connectivity: connectivity,
        );
        s.addListener(() {});
        return s;
      }, grace: const Duration(milliseconds: 20));
      final a = hub.acquire('r1');
      final b = hub.acquire('r1');
      expect(identical(a, b), isTrue);
      hub.release('r1');
      hub.release('r1');
      // Volta dentro do prazo (pedido → ficha): a mesma sessão.
      expect(identical(hub.acquire('r1'), a), isTrue);
      hub.release('r1');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final c = hub.acquire('r1');
      expect(identical(c, a), isFalse);
      expect(made, ['r1', 'r1']);
      expect(disposed, isEmpty);
      hub.dispose();
      connectivity.dispose();
    });
  });

  group('payload e mapeamentos', () {
    test('ordem preferida: com acentos primeiro, por chave', () {
      final out = preferredFieldOrder([
        {'key': 'a', 'value': 'JOAO'},
        {'key': 'b', 'value': '1'},
        {'key': 'a', 'value': 'João'},
      ]);
      expect([for (final f in out) f['value']], ['João', 'JOAO', '1']);
    });

    test('sem "lido" não vão campos nem coberturas', () {
      final p = readingPayload(
        ReadingResult(
          docType: 'desconhecido',
          status: ReadingStatus.semLeitura,
          warnings: const ['tipo_nao_reconhecido'],
        ),
      );
      expect(p['status'], 'sem_leitura');
      expect(p['fields'], isEmpty);
      expect(p['coverages'], isEmpty);
    });

    test('invalid_field: tira a chave ou o índice', () {
      final p = <String, Object?>{
        'status': 'lido',
        'fields': [
          {'key': 'a'},
          {'key': 'b'},
        ],
      };
      expect(withoutInvalidField(p, 'a')!['fields'], [
        {'key': 'b'},
      ]);
      expect(withoutInvalidField(p, '1')!['fields'], [
        {'key': 'a'},
      ]);
      expect(withoutInvalidField(p, 'z'), isNull);
      expect(withoutInvalidField(p, null), isNull);
    });

    test('itens Dado → campos: rótulo mais comprido e "Dados do pedido"', () {
      final fields = [
        formField('tomador.morada', label: 'Morada'),
        formField('imovel.morada_risco', label: 'Morada do risco'),
        formField('imovel.ano_obras', label: 'Ano das obras'),
        formField('vida.prazo_anos', label: 'Prazo (anos)'),
        formField('pedido.item_7', label: 'Percentagem de obra realizada'),
      ];
      final rows = [
        _data('d1', 2, 'Morada do risco, se diferente da do tomador', 'Rua A'),
        _data('d2', 3, 'Morada', 'Rua B'),
        _data(
          'd3',
          8,
          'Ano das obras (canalização, eletricidade, etc.)',
          '2010',
        ),
        _data('d4', 5, 'Prazo', '30'),
        _data('d5', 7, 'Percentagem de obra realizada', '40%'),
        _data('d6', 9, 'CAE', '47111'),
        _data('d7', 10, 'Morada', '   '),
      ];
      final map = clientAnswerMappings(rows, fields);
      expect(
        {for (final m in map) m.itemId: m.fieldKey},
        {
          'd1': 'imovel.morada_risco',
          'd2': 'tomador.morada',
          'd3': 'imovel.ano_obras',
          'd4': 'vida.prazo_anos',
          'd5': 'pedido.item_7',
        },
      );
      expect(clientValues(rows, map)['tomador.morada'], 'Rua B');
    });

    test('seguradora pelo nome escrito (D5)', () {
      expect(insurerKeyFor('Fidelidade'), 'fidelidade');
      expect(insurerKeyFor('seguradoras unidas'), 'tranquilidade');
      expect(insurerKeyFor('Atlântida'), isNull);
      expect(insurerKeyFor(null), isNull);
    });

    test('só PDF e imagens do bucket têm leitura', () {
      expect(isReadableFile(_file('a', 'a.pdf', FileMime.pdf)), isTrue);
      expect(isReadableFile(_file('b', 'b.heic', 'image/heic')), isFalse);
    });
  });
}
