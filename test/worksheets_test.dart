import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/public_data/domain/packages.dart';
import 'package:sat_certifica/features/public_data/domain/worksheets.dart';

void main() {
  test(
    'Agrupa por periodo sin mezclar moneda, estado ni duplicados conflictivos',
    () {
      final index = PackageIndex();
      void add(
        int i,
        String month,
        String amount, {
        String currency = 'MXN',
        String? state,
      }) {
        index.add(
          PackageRow(
            '11111111-2222-3333-4444-55555555555$i',
            'AAA010101AAA',
            'BBB010101BBB',
            amount,
            'CFDI',
            period: month,
            currency: currency,
            documentType: 'I',
            state: state,
          ),
        );
      }

      add(1, '2025-01', '1.000001');
      add(2, '2025-02', '2.999999');
      add(3, '2025-02', '3', currency: 'USD');
      add(4, '2025-02', '4');
      add(4, '2025-02', '4', state: 'Cancelado');
      add(5, '2025-02', '55');
      add(5, '2025-03', '55');
      final report = worksheet(index);
      expect(
        report,
        contains(
          '2025|AAA010101AAA|BBB010101BBB|MXN|I|Sin metadatos|2|4.000000',
        ),
      );
      expect(report, contains('USD|I|Sin metadatos|1|3.000000'));
      expect(report, contains('MXN|I|Cancelado|1|4.000000'));
      expect(report, contains('Duplicado con diferencias'));
      expect(report, isNot(contains('|55.000000')));
    },
  );
}
