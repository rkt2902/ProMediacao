// Reconhecimento da seguradora pelo texto (4.13): só pelo nome. (O NIF da
// seguradora não está na lista: sem fonte verificada nesta tarefa.)

import 'text_model.dart';
import 'validators.dart';

class InsurerInfo {
  const InsurerInfo(this.key, this.name, this.aliases);
  final String key;
  final String name;
  final List<String> aliases;
}

const knownInsurers = [
  InsurerInfo('fidelidade', 'Fidelidade', ['fidelidade']),
  InsurerInfo('tranquilidade', 'Tranquilidade', [
    'tranquilidade',
    'seguradoras unidas',
  ]),
  InsurerInfo('allianz', 'Allianz', ['allianz']),
  InsurerInfo('ageas', 'Ageas', ['ageas']),
  InsurerInfo('zurich', 'Zurich', ['zurich']),
  InsurerInfo('axa', 'AXA', ['axa']),
  InsurerInfo('liberty', 'Liberty', ['liberty seguros', 'liberty']),
  InsurerInfo('mapfre', 'Mapfre', ['mapfre']),
  InsurerInfo('generali', 'Generali', ['generali']),
  InsurerInfo('logo', 'Logo', ['logo seguros']),
  InsurerInfo('lusitania', 'Lusitânia', ['lusitania']),
  InsurerInfo('real_vida', 'Real Vida', ['real vida']),
  InsurerInfo('ok_teleseguros', 'OK! Teleseguros', [
    'ok! teleseguros',
    'ok teleseguros',
  ]),
  InsurerInfo('victoria', 'Victoria', ['victoria seguros', 'victoria']),
  InsurerInfo('una', 'UNA Seguros', ['una seguros']),
  InsurerInfo('metlife', 'MetLife', ['metlife']),
  InsurerInfo('cardif', 'BNP Paribas Cardif', ['cardif']),
  InsurerInfo('medis', 'Médis', ['medis']),
  InsurerInfo('berkley', 'Berkley', ['berkley']),
  InsurerInfo('mutuamad', 'Mutuamad', ['mutuamad']),
];

class InsurerMatch {
  const InsurerMatch(this.insurer, this.page, this.box);
  final InsurerInfo insurer;
  final int page;
  final BoxRect? box;
}

bool _isWord(String c) => RegExp(r'[a-z0-9]').hasMatch(c);

/// A seguradora mais mencionada (desempate: a que aparece primeiro).
InsurerMatch? detectInsurer(DocText doc) {
  final counts = <String, int>{};
  final first = <String, (int, TextLine, int)>{};
  var order = 0;
  for (final p in doc.pages) {
    for (final l in p.lines) {
      final f = fold(l.text);
      for (final ins in knownInsurers) {
        for (final a in ins.aliases) {
          var from = 0;
          while (true) {
            final i = f.indexOf(a, from);
            if (i < 0) break;
            from = i + a.length;
            final okL = i == 0 || !_isWord(f[i - 1]);
            final okR = from >= f.length || !_isWord(f[from]);
            if (!okL || !okR) continue;
            counts[ins.key] = (counts[ins.key] ?? 0) + 1;
            first.putIfAbsent(ins.key, () => (p.number, l, order));
          }
        }
      }
      order++;
    }
  }
  if (counts.isEmpty) return null;
  final keys = counts.keys.toList()
    ..sort((a, b) {
      final c = counts[b]!.compareTo(counts[a]!);
      return c != 0 ? c : first[a]!.$3.compareTo(first[b]!.$3);
    });
  final k = keys.first;
  final ins = knownInsurers.firstWhere((e) => e.key == k);
  final (page, line, _) = first[k]!;
  return InsurerMatch(ins, page, line.box);
}
