import 'dart:convert';
import 'dart:math';

import 'package:pointycastle/export.dart';

import 'der.dart';

const rsaId = '1.2.840.113549.1.1.1',
    pbes = '1.2.840.113549.1.5.13',
    pbkdf = '1.2.840.113549.1.5.12',
    des3 = '1.2.840.113549.3.7';
Bytes randomBytes(int count) {
  final rng = Random.secure();
  return bytes(List.generate(count, (_) => rng.nextInt(256)));
}

RSAPrivateKey generateKey() {
  final generator = RSAKeyGenerator()
    ..init(
      ParametersWithRandom(
        RSAKeyGeneratorParameters(BigInt.from(65537), 2048, 64),
        FortunaRandom()..seed(KeyParameter(randomBytes(32))),
      ),
    );
  return generator.generateKeyPair().privateKey;
}

Bytes publicInfo(RSAPrivateKey key) => seq([
  algorithm(rsaId),
  tlv(3, [
    0,
    ...seq([number(key.modulus!), number(key.publicExponent!)]),
  ]),
]);
Bytes sign(RSAPrivateKey key, Bytes data) {
  final signer = RSASigner(SHA1Digest(), '06052b0e03021a')
    ..init(true, PrivateKeyParameter<RSAPrivateKey>(key));
  return signer.generateSignature(data).bytes;
}

Bytes _crypt(
  bool encrypt,
  Bytes password,
  Bytes input,
  Bytes salt,
  Bytes iv,
  int iterations,
  String cipherId,
  bool sha256,
) {
  final size = switch (cipherId) {
    des3 => 24,
    '2.16.840.1.101.3.4.1.42' => 32,
    '2.16.840.1.101.3.4.1.2' => 16,
    _ => throw const FormatException('Cifrado no admitido'),
  };
  if (iterations < 1 ||
      iterations > 1000000 ||
      salt.length > 128 ||
      iv.length != (cipherId == des3 ? 8 : 16)) {
    throw const FormatException('Parámetros PKCS#8 inválidos');
  }
  final derivation = PBKDF2KeyDerivator(
    HMac(sha256 ? SHA256Digest() : SHA1Digest(), 64),
  )..init(Pbkdf2Parameters(salt, iterations, size));
  final secret = derivation.process(password);
  try {
    final block = CBCBlockCipher(
      cipherId == des3 ? DESedeEngine() : AESEngine(),
    );
    final pad = PKCS7Padding();
    final data = encrypt
        ? bytes([
            ...input,
            ...List.filled(block.blockSize - input.length % block.blockSize, 0),
          ])
        : bytes(input);
    if (encrypt) pad.addPadding(data, input.length);
    block.init(encrypt, ParametersWithIV(KeyParameter(secret), iv));
    final out = Bytes(data.length);
    for (int i = 0; i < data.length; i += block.blockSize) {
      block.processBlock(data, i, out, i);
    }
    return encrypt ? out : out.sublist(0, out.length - pad.padCount(out));
  } finally {
    secret.fillRange(0, secret.length, 0);
  }
}

Bytes encryptKey(RSAPrivateKey key, String password) {
  final p = key.p!, q = key.q!, d = key.privateExponent!;
  final inner = seq(
    [
      BigInt.zero,
      key.modulus!,
      key.publicExponent!,
      d,
      p,
      q,
      d % (p - BigInt.one),
      d % (q - BigInt.one),
      q.modInverse(p),
    ].map(number).toList(),
  );
  final plain = seq([number(BigInt.zero), algorithm(rsaId), octets(inner)]);
  final salt = randomBytes(8), iv = randomBytes(8);
  try {
    final encrypted = _crypt(
      true,
      latin1.encode(password),
      plain,
      salt,
      iv,
      2048,
      des3,
      false,
    );
    return seq([
      seq([
        oid(pbes),
        seq([
          seq([
            oid(pbkdf),
            seq([octets(salt), number(BigInt.from(2048))]),
          ]),
          seq([oid(des3), octets(iv)]),
        ]),
      ]),
      octets(encrypted),
    ]);
  } finally {
    plain.fillRange(0, plain.length, 0);
    inner.fillRange(0, inner.length, 0);
  }
}

RSAPrivateKey decryptKey(Bytes input, String password) {
  // Certifica 4.10 fuerza ISO-8859-1. Otras herramientas usan UTF-8.
  if (password.codeUnits.every((c) => c <= 255)) {
    try {
      return _decrypt(input, latin1.encode(password));
    } on FormatException {
      if (password.codeUnits.every((c) => c < 128)) rethrow;
    }
  }
  return _decrypt(input, utf8.encode(password));
}

RSAPrivateKey _decrypt(Bytes input, Bytes encoded) {
  Bytes? plain;
  try {
    final top = Node.parse(input).children;
    final alg = top.first.children;
    final params = alg[1].children;
    final kdf = params.first.children;
    if (alg.first.id != pbes || kdf.first.id != pbkdf) {
      throw const FormatException('Se requiere PKCS#8 PBES2');
    }
    final k = kdf[1].children, cipher = params[1].children;
    final prf = k.last.tag == 48
        ? k.last.children.first.id
        : '1.2.840.113549.2.7';
    if (!['1.2.840.113549.2.7', '1.2.840.113549.2.9'].contains(prf)) {
      throw const FormatException('PRF desconocida');
    }
    plain = _crypt(
      false,
      encoded,
      top[1].value,
      k.first.value,
      cipher[1].value,
      k[1].integer.toInt(),
      cipher.first.id,
      prf.endsWith('.9'),
    );
    return parsePrivateKey(plain);
  } catch (_) {
    throw const FormatException(
      'Contraseña incorrecta o llave PKCS#8 no compatible.',
    );
  } finally {
    plain?.fillRange(0, plain.length, 0);
  }
}

// The caller owns the temporary cleartext buffer and clears it after parsing.
RSAPrivateKey parsePrivateKey(Bytes plain) {
  final info = Node.parse(plain).children;
  if (info[1].children.first.id != rsaId) throw const FormatException();
  final key = Node.parse(info[2].value).children.map((n) => n.integer).toList();
  if (key.length != 9 || key[1] != key[4] * key[5] || key[1].bitLength > 4096) {
    throw const FormatException();
  }
  final a = key[4] - BigInt.one, b = key[5] - BigInt.one;
  if (key[2] != BigInt.from(65537) ||
      (key[2] * key[3]) % (a * b ~/ a.gcd(b)) != BigInt.one) {
    throw const FormatException();
  }
  return RSAPrivateKey(key[1], key[2].modInverse(a * b), key[4], key[5]);
}
