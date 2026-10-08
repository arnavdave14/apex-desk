import 'package:flutter_test/flutter_test.dart';
import 'package:project_office/services/license_service.dart';
import 'package:project_office/services/machine_id_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('License Deactivation Unit & Integration Tests', () {
    test('Machine ID remains strictly identical before, during, and after deactivation', () async {
      final machineIdBefore = await MachineIdService.instance.getMachineId();
      expect(machineIdBefore, startsWith('JS-'));
      expect(machineIdBefore.length, equals(22));

      final deactivationResult = await LicenseService.instance.deactivateLicense();
      expect(deactivationResult.isValid, isFalse);
      expect(deactivationResult.state, equals(LicenseStatusState.unlicensed));

      final machineIdAfter = await MachineIdService.instance.getMachineId();
      expect(machineIdAfter, equals(machineIdBefore));
    });

    test('License file is safely removed on deactivation', () async {
      final licenseFile = await LicenseService.instance.getLicenseFile();
      
      // Deactivate
      final result = await LicenseService.instance.deactivateLicense();
      expect(result.isValid, isFalse);
      expect(result.state, equals(LicenseStatusState.unlicensed));
      expect(licenseFile.existsSync(), isFalse);

      final checkResult = await LicenseService.instance.checkCurrentLicense();
      expect(checkResult.isValid, isFalse);
      expect(checkResult.state, equals(LicenseStatusState.unlicensed));
    });

    test('Attempting to activate an invalid key after deactivation fails safely', () async {
      await LicenseService.instance.deactivateLicense();

      final invalidResult = await LicenseService.instance.activateLicenseKey("INVALID_SAMPLE_KEY_9999");
      expect(invalidResult.isValid, isFalse);

      final checkResult = await LicenseService.instance.checkCurrentLicense();
      expect(checkResult.isValid, isFalse);
    });
  });
}
