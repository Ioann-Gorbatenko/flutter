import 'dart:async';
import 'dart:io';

import 'package:flutter_application_1/services/user_error_message.dart';
import 'package:flutter_application_1/services/yandex_disk_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Explains common download failures without exposing technical details',
    () {
      const action = 'Не удалось обновить ноты';
      final offline = userErrorMessage(
        const SocketException('example.invalid'),
        action,
      );
      expect(offline, contains('Проверьте подключение'));
      expect(offline, isNot(contains('example.invalid')));
      expect(
        userErrorMessage(TimeoutException('connection'), action),
        contains('Сервис долго не отвечает'),
      );
      expect(
        userErrorMessage(const RemoteFileException(404), action),
        contains('Материал недоступен'),
      );
      expect(
        userErrorMessage(const FileSystemException('write failed'), action),
        contains('Проверьте свободное место'),
      );
    },
  );
}
