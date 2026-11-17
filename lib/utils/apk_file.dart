import 'dart:io';

/// Maximum bytes at the tail of a ZIP archive that can hold the End of Central
/// Directory (EOCD) record (22-byte fixed header + 65535-byte comment).
const _maxEocdTailSize = 22 + 0xFFFF;
const _minEocdSize = 22;

/// Whether [file] carries both a ZIP local file header (`PK\x03\x04`) and a
/// valid End of Central Directory record (`PK\x05\x06`) matching the trailing
/// comment length.
bool isValidApkFile(File file) {
  try {
    if (!file.existsSync()) return false;
    final length = file.lengthSync();
    if (length < _minEocdSize) return false;

    final raf = file.openSync();
    try {
      final header = raf.readSync(4);
      if (header.length != 4 ||
          header[0] != 0x50 ||
          header[1] != 0x4B ||
          header[2] != 0x03 ||
          header[3] != 0x04) {
        return false;
      }

      final tailSize = length < _maxEocdTailSize ? length : _maxEocdTailSize;
      raf.setPositionSync(length - tailSize);
      final tail = raf.readSync(tailSize);
      for (var i = tail.length - _minEocdSize; i >= 0; i--) {
        if (tail[i] == 0x50 &&
            tail[i + 1] == 0x4B &&
            tail[i + 2] == 0x05 &&
            tail[i + 3] == 0x06) {
          final commentLength = tail[i + 20] | (tail[i + 21] << 8);
          if (commentLength == tail.length - (i + _minEocdSize)) {
            return true;
          }
        }
      }
      return false;
    } finally {
      raf.closeSync();
    }
  } on Object catch (_) {
    return false;
  }
}
