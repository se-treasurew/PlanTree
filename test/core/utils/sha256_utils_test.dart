import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/utils/sha256_utils.dart';

void main() {
  test('Sha256Hasher matches standard FIPS 180-4 vectors', () {
    expect(
      sha256HexFromBytes(const <int>[]),
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    );
    expect(
      sha256HexFromBytes(utf8.encode('abc')),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(
      sha256HexFromBytes(
        utf8.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
      ),
      '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
    );
  });

  test('Sha256Hasher streaming chunks produce identical digest across boundaries', () {
    final List<int> payload = List<int>.generate(1024 + 57, (int i) => (i * 31 + 7) & 0xFF);
    final String singleShot = sha256HexFromBytes(payload);

    final Sha256Hasher chunked = Sha256Hasher();
    for (int i = 0; i < payload.length; i += 13) {
      final int end = (i + 13) > payload.length ? payload.length : i + 13;
      chunked.add(payload.sublist(i, end));
    }
    expect(chunked.digestHex(), singleShot);
    expect(() => chunked.add(const <int>[1]), throwsStateError);
  });
}
