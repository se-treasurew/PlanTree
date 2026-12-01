import 'dart:math' as math;
import 'dart:typed_data';

/// Streaming pure-Dart SHA-256 digest calculator (FIPS 180-4) with zero
/// third-party dependencies.
class Sha256Hasher {
  Sha256Hasher() : _state = Uint32List.fromList(_initialState);

  static const int _mask32 = 0xFFFFFFFF;
  static const int _blockSize = 64;

  static final Uint32List _initialState = _deriveRootWords(8, 2);
  static final Uint32List _roundKeys = _deriveRootWords(64, 3);

  final Uint32List _state;
  final Uint8List _pending = Uint8List(_blockSize);
  final Uint32List _schedule = Uint32List(64);
  int _pendingLen = 0;
  int _totalBytes = 0;
  bool _finalized = false;

  static Uint32List _deriveRootWords(int count, int rootDegree) {
    final Uint32List words = Uint32List(count);
    int found = 0;
    int candidate = 2;
    while (found < count) {
      if (_isPrime(candidate)) {
        final double root = rootDegree == 2
            ? math.sqrt(candidate)
            : math.pow(candidate, 1.0 / rootDegree).toDouble();
        final double frac = root - root.floorToDouble();
        words[found++] = (frac * 4294967296.0).floor() & _mask32;
      }
      candidate++;
    }
    return words;
  }

  static bool _isPrime(int n) {
    if (n < 2) return false;
    for (int d = 2; d * d <= n; d++) {
      if (n % d == 0) return false;
    }
    return true;
  }

  static int _rotr(int value, int shift) =>
      ((value >>> shift) | ((value << (32 - shift)) & _mask32)) & _mask32;

  /// Feeds a chunk of bytes into the running digest.
  void add(List<int> chunk) {
    if (_finalized) {
      throw StateError('Sha256Hasher has already been finalized.');
    }
    int offset = 0;
    final int len = chunk.length;
    _totalBytes += len;

    if (_pendingLen > 0) {
      final int take = math.min(_blockSize - _pendingLen, len);
      for (int i = 0; i < take; i++) {
        _pending[_pendingLen + i] = chunk[i] & 0xFF;
      }
      _pendingLen += take;
      offset += take;
      if (_pendingLen == _blockSize) {
        _compress(_pending, 0);
        _pendingLen = 0;
      }
    }

    while (offset + _blockSize <= len) {
      _compress(chunk, offset);
      offset += _blockSize;
    }

    while (offset < len) {
      _pending[_pendingLen++] = chunk[offset++] & 0xFF;
    }
  }

  /// Finalizes the digest and returns the 64-char lowercase hexadecimal string.
  String digestHex() {
    if (!_finalized) {
      _finalized = true;
      final int totalBits = _totalBytes * 8;
      _pending[_pendingLen++] = 0x80;
      if (_pendingLen > 56) {
        while (_pendingLen < _blockSize) {
          _pending[_pendingLen++] = 0;
        }
        _compress(_pending, 0);
        _pendingLen = 0;
      }
      while (_pendingLen < 56) {
        _pending[_pendingLen++] = 0;
      }
      final int highBits = (totalBits ~/ 4294967296) & _mask32;
      final int lowBits = totalBits & _mask32;
      _pending[56] = (highBits >>> 24) & 0xFF;
      _pending[57] = (highBits >>> 16) & 0xFF;
      _pending[58] = (highBits >>> 8) & 0xFF;
      _pending[59] = highBits & 0xFF;
      _pending[60] = (lowBits >>> 24) & 0xFF;
      _pending[61] = (lowBits >>> 16) & 0xFF;
      _pending[62] = (lowBits >>> 8) & 0xFF;
      _pending[63] = lowBits & 0xFF;
      _compress(_pending, 0);
      _pendingLen = 0;
    }
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < 8; i++) {
      out.write(_state[i].toRadixString(16).padLeft(8, '0'));
    }
    return out.toString();
  }

  void _compress(List<int> data, int base) {
    for (int i = 0; i < 16; i++) {
      final int p = base + i * 4;
      _schedule[i] = ((data[p] & 0xFF) << 24) |
          ((data[p + 1] & 0xFF) << 16) |
          ((data[p + 2] & 0xFF) << 8) |
          (data[p + 3] & 0xFF);
    }
    for (int i = 16; i < 64; i++) {
      final int prev15 = _schedule[i - 15];
      final int prev2 = _schedule[i - 2];
      final int s0 = _rotr(prev15, 7) ^ _rotr(prev15, 18) ^ (prev15 >>> 3);
      final int s1 = _rotr(prev2, 17) ^ _rotr(prev2, 19) ^ (prev2 >>> 10);
      _schedule[i] =
          (_schedule[i - 16] + s0 + _schedule[i - 7] + s1) & _mask32;
    }

    int a = _state[0];
    int b = _state[1];
    int c = _state[2];
    int d = _state[3];
    int e = _state[4];
    int f = _state[5];
    int g = _state[6];
    int h = _state[7];

    for (int i = 0; i < 64; i++) {
      final int bigS1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final int choose = (e & f) ^ ((~e & _mask32) & g);
      final int t1 = (h + bigS1 + choose + _roundKeys[i] + _schedule[i]) & _mask32;
      final int bigS0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final int majority = (a & b) ^ (a & c) ^ (b & c);
      final int t2 = (bigS0 + majority) & _mask32;

      h = g;
      g = f;
      f = e;
      e = (d + t1) & _mask32;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & _mask32;
    }

    _state[0] = (_state[0] + a) & _mask32;
    _state[1] = (_state[1] + b) & _mask32;
    _state[2] = (_state[2] + c) & _mask32;
    _state[3] = (_state[3] + d) & _mask32;
    _state[4] = (_state[4] + e) & _mask32;
    _state[5] = (_state[5] + f) & _mask32;
    _state[6] = (_state[6] + g) & _mask32;
    _state[7] = (_state[7] + h) & _mask32;
  }
}

/// Computes the lowercase 64-character SHA-256 hex digest of [bytes].
String sha256HexFromBytes(List<int> bytes) {
  final Sha256Hasher hasher = Sha256Hasher()..add(bytes);
  return hasher.digestHex();
}
