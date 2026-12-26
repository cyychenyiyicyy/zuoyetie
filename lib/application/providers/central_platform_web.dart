String currentPlatformName() => 'web';
String currentOsVersion() => 'browser';
String currentHostName() => '浏览器';
Future<String> readStableMachineId(String dataDir) async => '';
Future<String> readPrimaryMacAddress() async => '';
Future<String?> readEnrollmentProvisioningFile(String dataDir) async => null;
Future<void> deleteEnrollmentProvisioningFile(String dataDir) async {}
