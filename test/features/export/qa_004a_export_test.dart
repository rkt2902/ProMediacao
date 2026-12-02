// QA da 004a (tarefa 7): exportação com conteúdo longo, conflito e células
// perigosas. Escreve exemplos em `test/features/export/out/` (ignorado pelo
// git) para leitura com pdftotext / LibreOffice. Dados fictícios.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/export/export.dart';
import 'package:promediacao/features/mediator/application/form_controller.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';

import 'fixtures.dart';
import 'pdf_text.dart';
import 'xlsx_read.dart';

FormFieldRow _row(
  String key,
  String label,
  int pos, {
  String? value,
  FieldOrigin? origin = FieldOrigin.mediador,
  bool required = false,
  bool conflict = false,
  String? validator,
  List<FormCandidate> candidates = const [],
}) => FormFieldRow(
  fieldKey: key,
  block: key.startsWith('tomador.')
      ? FormBlock.tomador
      : key.startsWith('seguro.')
      ? FormBlock.seguro
      : FormBlock.especificos,
  label: label,
  required: required,
  validator: validator,
  maxLen: 1000,
  position: pos,
  value: value,
  valueValid: null,
  origin: value == null ? null : origin,
  status: conflict ? FieldStatus.aConfirmar : FieldStatus.confirmado,
  chosen: false,
  inConflict: conflict,
  candidates: candidates,
);

// 1000 caracteres com acentos, €, º e uma "palavra" de 140 caracteres sem
// espaços (IBAN ou URL colado): tem de quebrar sem cortar.
final String _longWord = 'PT50${'0123456789' * 13}ABCDEF';
final String _longText = () {
  final b = StringBuffer(
    'Condução habitual pelo cônjuge; garagem própria em Viseu; 3.º andar; '
    'valor pretendido 12 500,00 €; ',
  );
  b.write('$_longWord ');
  while (b.length < 1000) {
    b.write('ação çã º € ');
  }
  return b.toString().substring(0, 1000);
}();

FormSnapshot _longSnapshot() {
  final base = sampleSnapshot();
  return FormSnapshot(
    detail: base.detail,
    fields: [
      _row(
        'tomador.nome_completo',
        'Nome completo',
        101,
        required: true,
        value:
            'Maria da Conceição Gonçalves Sant’Ana de Albuquerque e '
            'Vasconcelos Figueiredo',
      ),
      _row(
        'tomador.data_nascimento',
        'Data de nascimento',
        105,
        required: true,
        validator: 'date',
        conflict: true,
        candidates: const [
          FormCandidate(
            id: 'k1',
            value: '14/03/1958',
            origin: FieldOrigin.documento,
            isValid: true,
            sourceDocType: 'cc',
          ),
          FormCandidate(
            id: 'k2',
            value: '14/08/1958',
            origin: FieldOrigin.documento,
            isValid: true,
            sourceDocType: 'cc',
          ),
        ],
      ),
      _row('tomador.telefone', 'Telefone', 112, value: '+351912345678'),
      _row('tomador.email', 'Email', 111, value: '@utilizador'),
      _row('seguro.observacoes', 'Observações', 299, value: _longText),
      _row('automovel.marca_modelo', 'Marca e modelo', 303, value: '-1+2'),
    ],
    coverages: const [],
    documents: base.documents,
    status: null,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'PDF com texto longo: quebra sem cortar, 1 a 3 páginas (5.3, 5.7)',
    () async {
      final f = await buildFormPdf(
        _longSnapshot(),
        exportedBy: 'Ana Martins',
        now: exportedAt,
      );
      final t = extractPdfText(f.bytes);
      expect(t.pages.length, inInclusiveRange(1, 3));
      final flat = t.flat;
      // Sem espaços: a palavra longa e o texto inteiro estão lá.
      final joined = flat.replaceAll(' ', '');
      expect(joined, contains(_longWord));
      expect(joined, contains(_longText.replaceAll(' ', '')));
      expect(flat, contains('Sant’Ana'));
      expect(flat, contains('EM CONFLITO'));
      expect(flat, contains('+351912345678'));
      expect(flat, contains('@utilizador'));
      final dir = Directory('test/features/export/out')
        ..createSync(recursive: true);
      File('${dir.path}/qa-longo-${f.fileName}').writeAsBytesSync(f.bytes);
    },
  );

  test(
    'Excel: conflito com estado, telefone e fórmulas como texto (5.4, 5.5)',
    () async {
      final x = await buildFormXlsx(_longSnapshot(), now: exportedAt);
      final ficha = readXlsx(x.bytes).sheet('Ficha');
      String col(String label, String c) {
        final r = ficha.rowWhere('B', label)!;
        return r.firstWhere((x) => x.ref.startsWith(c)).value;
      }

      expect(col('Data de nascimento', 'E'), 'Em conflito');
      expect(col('Telefone', 'C'), '+351912345678');
      expect(col('Email', 'C'), '@utilizador');
      expect(col('Marca e modelo', 'C'), '-1+2');
      expect(col('Observações', 'C'), _longText);
      final dir = Directory('test/features/export/out')
        ..createSync(recursive: true);
      File('${dir.path}/qa-longo-${x.fileName}').writeAsBytesSync(x.bytes);
    },
  );
}
