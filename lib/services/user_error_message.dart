import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'yandex_disk_service.dart';

String userErrorMessage(Object error, String action) {
  final reason = switch (error) {
    SocketException() =>
      'Нет связи с интернетом. Проверьте подключение и повторите попытку.',
    TimeoutException() => 'Сервис долго не отвечает. Попробуйте ещё раз.',
    http.ClientException() || HandshakeException() =>
      'Не удалось связаться с сервисом. Проверьте подключение или попробуйте позже.',
    RemoteFileException(statusCode: 403 || 404 || 410) =>
      'Материал недоступен. Если это повторяется, сообщите руководителю.',
    RemoteFileException() =>
      'Сервис загрузки сейчас недоступен. Попробуйте позже.',
    FileSystemException() =>
      'Не удалось прочитать или сохранить файл. Проверьте свободное место и повторите попытку.',
    FormatException() || TypeError() =>
      'Файл или данные повреждены. Попробуйте обновить раздел позже.',
    _ => 'Попробуйте ещё раз позже.',
  };
  return '$action. $reason';
}
