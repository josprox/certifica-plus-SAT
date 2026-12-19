import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';
import 'package:sat_certifica/features/cfdi/presentation/cfdi_model.dart';
import 'package:sat_certifica/features/public_data/data/resources.dart';
import 'package:sat_certifica/features/public_data/presentation/data_model.dart';

class FakeStatus implements CfdiLookup {
  int calls = 0;
  @override
  Future<Receipt> consult(Cfdi invoice) async {
    calls++;
    return Receipt(
      calls == 3 ? InvoiceStatus.cancelled : InvoiceStatus.current,
    );
  }
}

void main() {
  testWidgets('Seguimiento optativo, se detiene al cancelar', (tester) async {
    final fake = FakeStatus();
    final vm = CfdiModel(
      lookup: fake,
      pick: () async => const Cfdi('AAA', 'BBB', '0', 'uuid', 'abcdefgh'),
    );
    await vm.select();
    await vm.consult();
    await tester.pump(const Duration(days: 1));
    expect(fake.calls, 1);
    vm.watch(true);
    await tester.pump(const Duration(days: 1));
    expect(fake.calls, 2);
    await tester.pump(const Duration(days: 1));
    expect(vm.receipt?.status, InvoiceStatus.cancelled);
    expect(vm.watching, isFalse);
    await tester.pump(const Duration(days: 1));
    expect(fake.calls, 3);
    vm.dispose();
  });
  test('Cruce indica cobertura parcial y no transmite RFC', () async {
    final requests = <Uri>[];
    final client = PublicFiles(
      factory: () => MockClient((request) async {
        requests.add(request.url);
        if (request.url == SatResource.overdue.uri) {
          return http.Response('', 500);
        }
        return http.Response('RFC,Supuesto\nAAA010101AAA,Ejemplo', 200);
      }),
    );
    final vm = DataModel(false, filesClient: client);
    await vm.scan('AAA010101AAA');
    expect(
      requests.toSet(),
      SatResource.values.where((s) => s.isList).map((s) => s.uri).toSet(),
    );
    expect(vm.output, contains('15/16'));
    expect(vm.output, contains('incompleto'));
    expect(vm.output, contains('Operaciones · Ejemplo'));
    vm.setWeekly('AAA010101AAA');
    expect(vm.weekly, isTrue);
    vm.select(DataTool.audit);
    expect(vm.weekly, isFalse);
    vm.dispose();
    final demo = DataModel(true, filesClient: client);
    await demo.scan('AAA010101AAA');
    expect(demo.output, contains('16/16'));
    expect(requests.length, 16);
    demo.dispose();
  });
}
