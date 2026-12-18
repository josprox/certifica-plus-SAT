import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/core/crypto/der.dart';
import 'package:sat_certifica/features/certifica/data/services.dart';
import 'package:sat_certifica/features/certifica/application/generate.dart';
import 'package:sat_certifica/features/certifica/domain/request.dart';
import 'package:sat_certifica/features/certifica/presentation/request_model.dart';

class TestServices extends LocalServices {
  @override
  Future<void> validate(Job request) async {
    request.validateIdentity();
  }

  @override
  Future<Outputs> generate(Job request) async => {
    'demo.req': Bytes(1),
    'demo.key': Bytes(2),
  };
}

void main() {
  test(
    'SAT ID conserva datos al volver y descarta secretos al terminar',
    () async {
      final vm = RequestModel(FlowType.satId, services: TestServices());
      addTearDown(vm.dispose);
      await vm.advance();
      expect(vm.error, contains('autorización'));
      vm.authorize(true);
      vm.setValue('rfc', 'aaaa010101aa1');
      vm.setValue('curp', 'AAAA010101HDFBBB01');
      vm.setValue('mail', 'demo@example.org');
      await vm.advance();
      expect(vm.stage, Stage.secrets);
      vm.back();
      expect(vm.value('mail'), 'demo@example.org');
      await vm.advance();
      vm.setValue('pwd', 'ejemplo123');
      await vm.advance();
      expect(vm.error, contains('coinciden'));
      vm.setValue('confirm', 'ejemplo123');
      await vm.advance();
      expect(vm.stage, Stage.results);
      expect(vm.result!.length, 2);
      expect(vm.value('pwd'), isEmpty);
    },
  );
  test('Las sucursales mantienen identidad y se eliminan sus datos', () {
    final vm = RequestModel(FlowType.sellos);
    addTearDown(vm.dispose);
    vm.addBranch();
    vm.setValue('pwd0', 'demo');
    vm.removeBranch(0);
    expect(vm.value('pwd0'), isEmpty);
    expect(vm.branches, [1]);
    for (int i = 0; i < 50; i++) {
      vm.addBranch();
    }
    expect(vm.branches, hasLength(30));
  });
}
