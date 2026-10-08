import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/services/license_service.dart';
import 'package:project_office/services/machine_id_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Test RSA Key generated for Machine ID 'JS-A7F4-92BC-81DE-45X2'
  const validTestKey =
      "APEXDESK-1.0:eyJjbGllbnRfbmFtZSI6Ikpvc2hpIFNjYWxlIFRlc3QiLCJpc3N1ZWRfYXQiOiIyMDI2LTA5LTE0VDEyOjEzOjI2LjU2NzM0MVoiLCJsaWNlbnNlX2lkIjoiTElDLVRFU1QtMjAyNjA5MTQtMDAxIiwibGljZW5zZV90eXBlIjoiMSBZZWFyIiwibWFjaGluZV9pZCI6IkpTLUE3RjQtOTJCQy04MURFLTQ1WDIiLCJub3RlcyI6IkF1dG9tYXRlZCBUZXN0IEtleSIsInByb2R1Y3RfaWQiOiJBUEVYREVTS19ET0NVTUVOVFMiLCJzdGF0dXMiOiJBQ1RJVkUiLCJ2YWxpZF9mcm9tIjoiMjAyNi0wOS0xNFQwMDowMDowMC41NjczNDFaIiwidmFsaWRfdW50aWwiOiIyMDI3LTA5LTE0VDEyOjEzOjI2LjU2NzM0MVoiLCJ2ZXJzaW9uIjoiMS4wIn0=.Vy3izlw0DWYi2CxR5uVayVEt0Y4hYelA6SD5meup2Wm6JR55ryq+LxmyDyrVfdjUCshE+ZhNZNv1eHLLYgPtdkqEQsHRwYVuQT5JWIMHMfivdlEsGfS4gmm+BY1zOSR+uaur1styQbP4m5KdTDICDW6Evxq2X2urotWO50iaZ5D0gIEcpy08qZKtR9GY821kd/UxRujjObG2txeH2ZbThB6WBeZKSG2XxEbMoaQHjRG9m9hE0s5rYXdpODy4hIz/GNNji/nI33b4z/QnzcglezbFgwDWaStyV/XNX+Ox82EnkkA7nKQIXxDqJe5ZsAVyLRlpnVLVqUHEfgqOb8XaNg==";

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LicenseService RSA & Signature Unit Tests', () {
    test('Machine ID generation is deterministic and human readable', () async {
      final machineId1 = await MachineIdService.instance.getMachineId();
      final machineId2 = await MachineIdService.instance.getMachineId();

      expect(machineId1, equals(machineId2));
      expect(machineId1.startsWith("JS-"), true);
      expect(machineId1.length, equals(22)); // JS-XXXX-XXXX-XXXX-XXXX
    });

    test('Valid signed key passes RSA verification', () async {
      final result = await LicenseService.instance.validateLicenseString(validTestKey);
      
      // Signature is valid RSA signature
      expect(result.state, isNot(equals(LicenseStatusState.invalidSignature)));
      expect(result.state, isNot(equals(LicenseStatusState.corrupted)));
      expect(result.payload, isNotNull);
      expect(result.payload!.clientName, equals("Joshi Scale Test"));
      expect(result.payload!.productId, equals("APEXDESK_DOCUMENTS"));
    });

    test('Forged or modified signature is rejected', () async {
      // Tamper with signature by altering the last character
      final forgedKey = validTestKey.substring(0, validTestKey.length - 2) + "ZZ";
      final result = await LicenseService.instance.validateLicenseString(forgedKey);

      expect(result.isValid, false);
      expect(result.state, equals(LicenseStatusState.invalidSignature));
      expect(result.errorMessage, contains("signature is invalid"));
    });

    test('License for Machine A is rejected on Machine B', () async {
      final currentMachine = await MachineIdService.instance.getMachineId();
      final result = await LicenseService.instance.validateLicenseString(validTestKey);

      if (currentMachine != "JS-A7F4-92BC-81DE-45X2") {
        expect(result.isValid, false);
        expect(result.state, equals(LicenseStatusState.wrongMachine));
        expect(result.errorMessage, contains("not valid for this machine"));
      } else {
        expect(result.isValid, true);
      }
    });

    test('Empty or random text key is rejected', () async {
      final result1 = await LicenseService.instance.validateLicenseString("");
      expect(result1.isValid, false);

      final result2 = await LicenseService.instance.validateLicenseString("RANDOM_FAKE_KEY_12345");
      expect(result2.isValid, false);
      expect(result2.state, equals(LicenseStatusState.corrupted));
    });
  });
}
