import 'package:archive/archive.dart';

import '../../../core/crypto/der.dart';
import '../domain/request.dart';

Bytes bundle(Outputs files) {
  final archive = Archive();
  files.forEach((name, data) => archive.addFile(ArchiveFile.bytes(name, data)));
  return ZipEncoder().encodeBytes(archive);
}
