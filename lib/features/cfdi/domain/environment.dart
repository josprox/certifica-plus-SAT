import 'cfdi.dart';

enum CfdiEnvironment {
  sandbox('SW Sapien', 'api.test.sw.com.mx'),
  production('SAT', 'consultaqr.facturaelectronica.sat.gob.mx');

  const CfdiEnvironment(this.provider, this.host);
  final String provider, host;
  Uri get endpoint => Uri.https(host, '/ConsultaCFDIService.svc');
}

// Public test cases from lunasoft/sw-sdk-dotnet, Test_SW-sdk/Services/Status/Status_Test.cs.
enum SandboxExample {
  current(
    'Ejemplo vigente',
    Cfdi(
      'EKU9003173C9',
      'URE180429TM6',
      '10000.00',
      'cf6f2e04-85dd-49d7-87d0-b962b37e6004',
      'oxOSjA==',
    ),
  ),
  cancelled(
    'Ejemplo cancelado',
    Cfdi(
      'EKU9003173C9',
      'URE180429TM6',
      '199.16',
      'c95e482b-5599-4de7-aaad-a0b1b3617cbc',
      'oxOSjA==',
    ),
  );

  const SandboxExample(this.label, this.invoice);
  final String label;
  final Cfdi invoice;
}
