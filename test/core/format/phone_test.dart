import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/core/format/phone.dart';

void main() {
  test('formatPhone agrupa de 3 e não mexe no que não reconhece', () {
    expect(formatPhone('912345678'), '912 345 678');
    expect(formatPhone('912 345 678'), '912 345 678');
    expect(formatPhone('+351912345678'), '+351 912 345 678');
    expect(formatPhone('21 123'), '21 123');
  });
}
