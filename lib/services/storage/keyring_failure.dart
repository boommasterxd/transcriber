import 'package:flutter/services.dart';

/// Linux secure storage reports a locked or missing keyring through libsecret.
bool isKeyringFailure(Object error) =>
    error is PlatformException &&
    const {
      'KeyringLocked',
      'Libsecret error',
      'SecretNotFound',
    }.contains(error.code);
