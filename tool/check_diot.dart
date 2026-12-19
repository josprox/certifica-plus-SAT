import 'dart:io';

import 'package:sat_certifica/features/public_data/domain/batch.dart';

void main() {
  const sample = '02|AAA010101AAA|25000|90|3990|15|31|46|22|01';
  stdout.write(prepareBatch(sample, diot: true, domestic: true));
}
