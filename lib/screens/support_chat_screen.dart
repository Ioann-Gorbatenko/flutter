import 'dart:async';

import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SupportChatScreen extends StatefulWidget {
  @override
  _SupportChatScreenState createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  List<dynamic> categories = [];
  List<Map<String, dynamic>> chatMessages = [];
  List<dynamic> currentButtons = [];
  String? selectedCategory;
  static const String _chatHistoryKey = 'chat_history';
  final List<List<dynamic>> _stateHistory = [];
  final ScrollController _scrollController = ScrollController();
  bool _isAtBottom = true;
  int _newMessagesCount = 0;

  @override
  void initState() {
    super.initState();
    loadCategories();
    startChat();

    loadChatHistory();
    _scrollController.addListener(_scrollListener);
    Future.delayed(Duration.zero, () {
      if (!chatMessages.last['text'].contains(
        'Здравствуйте! Как мы можем вам помочь',
      )) {
        addMessage("Бот: Здравствуйте! Как мы можем вам помочь?");
      }
    });
    // Прокручиваем вниз после полной отрисовки виджетов
    Future.delayed(Duration.zero, () {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _scrollListener() {
    setState(() {
      _isAtBottom =
          _scrollController.position.pixels ==
          _scrollController.position.maxScrollExtent;
      if (_isAtBottom) {
        _newMessagesCount = 0;
      }
    });
  }

  Future<void> loadCategories() async {
    String data = await rootBundle.loadString('assets/categories.json');
    setState(() {
      categories = json.decode(data);
      currentButtons = categories;
    });
  }

  void startChat() {
    setState(() {
      chatMessages.add({
        'text': "Бот: Здравствуйте! Как мы можем вам помочь сегодня?",
        'time': DateTime.now(), // Сохраняем текущее время
        'isBotMessage': true, // Добавьте это
      });
    });
  }

  Future<void> saveChatHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final messagesJson =
        chatMessages
            .map(
              (msg) => json.encode({
                'text': msg['text'],
                'time': msg['time'].toIso8601String(),
                'id': msg['id'],
                'isReply': msg['isReply'] ?? false,
                'replyToText': msg['replyToText'] ?? '',
                'isBotMessage': msg['isBotMessage'] ?? false,
              }),
            )
            .toList();
    await prefs.setStringList(_chatHistoryKey, messagesJson);
  }

  Future<void> loadChatHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final savedMessages = prefs.getStringList(_chatHistoryKey);
    if (savedMessages != null) {
      setState(() {
        chatMessages =
            savedMessages.map((msgJson) {
              final msg = json.decode(msgJson);
              return {
                'text': msg['text'],
                'time': DateTime.parse(msg['time']),
                'id': msg['id'] ?? UniqueKey().toString(),
                'isReply': msg['isReply'] ?? false,
                'replyToText': msg['replyToText'] ?? '',
                'isBotMessage': msg['isBotMessage'] ?? false,
              };
            }).toList();
      });
    }
  }

  void clearChatHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_chatHistoryKey);
    setState(() {
      chatMessages.clear();
    });
  }

  void addMessage(
    String message, {
    bool isReply = false,
    String replyToText = '',
    String? messageId,
    bool isBotMessage = false,
  }) {
    // Проверяем, нет ли уже такого сообщения
    if (messageId != null &&
        chatMessages.any((msg) => msg['id'] == messageId)) {
      return;
    }

    setState(() {
      chatMessages.add({
        'text': message,
        'time': DateTime.now(),
        'id': messageId ?? UniqueKey().toString(),
        'isReply': isReply,
        'replyToText': replyToText,
        'isBotMessage': isBotMessage,
      });

      saveChatHistory(); // Убедитесь, что это не закомментировано

      if (!_isAtBottom) {
        _newMessagesCount++;
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_isAtBottom) {
          _scrollToBottom();
        }
      });
    });
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      try {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      } catch (e) {
        print('Ошибка при прокрутке: $e');
      }
    }
  }

  void handleButtonPress(dynamic item) {
    if (item['subcategories'] != null) {
      setState(() {
        _stateHistory.add(currentButtons);
        selectedCategory = item['category'];
        currentButtons = item['subcategories'];
        addMessage("Пользователь: ${item['category']}", isBotMessage: false);
        addMessage(
          "Бот: Выберите наиболее подходящую подтему.",
          isBotMessage: true,
        );
      });
    } else if (item['questions'] != null) {
      setState(() {
        _stateHistory.add(currentButtons);
        currentButtons = item['questions'];
        addMessage("Пользователь: ${item['name']}", isBotMessage: false);
        addMessage("Бот: Выберите вопрос.", isBotMessage: true);
      });
    } else if (item['question'] != null) {
      setState(() {
        addMessage("Пользователь: ${item['question']}", isBotMessage: false);
        addMessage("Бот: ${item['answer']}", isBotMessage: true);
      });
    } else if (item['firebase'] == true) {
      setState(() {
        addMessage("Пользователь: Обратиться к оператору", isBotMessage: false);
        addMessage(
          "Бот: Перенаправляем вас в Telegram для связи с руководителем хора...",
          isBotMessage: true,
        );
      });

      // Открываем ваш личный чат в Telegram через 500мс (для плавности)
      Future.delayed(Duration(milliseconds: 500), () {
        _openTelegramChat();
      });
    }
  }

  // ДОБАВИТЬ ЭТОТ МЕТОД В КОНЕЦ КЛАССА _SupportChatScreenState:

  /// Открывает личный чат с вами в Telegram
  void _openTelegramChat() {
    // 🔑 ВАЖНО: ЗАМЕНИТЕ 'your_telegram_username' НА ВАШ РЕАЛЬНЫЙ USERNAME (без @)
    final String yourTelegramUsername =
        'vanyagorbatenko63'; // ← СЮДА ВАШ USERNAME!

    final Uri telegramUrl = Uri.parse('https://t.me/$yourTelegramUsername');

    try {
      // Используем простой запуск без проверки (работает на всех платформах)
      launchUrl(telegramUrl);
    } catch (e) {
      // Если не удалось открыть — показываем ошибку
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Не удалось открыть Telegram. Убедитесь, что приложение установлено.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void goBack() {
    setState(() {
      if (_stateHistory.isNotEmpty) {
        currentButtons = _stateHistory.removeLast();
        if (chatMessages.last['text'].contains(
              'Выберите наиболее подходящую',
            ) ||
            chatMessages.last['text'].contains('Вы подключены к оператору')) {
          chatMessages.removeLast();
        }
        if (_stateHistory.isEmpty) {
          addMessage(
            "Бот: Выберите наиболее подходящую тему.",
            isBotMessage: true,
          );
        } else {
          addMessage(
            "Бот: Выберите наиболее подходящую подтему.",
            isBotMessage: true,
          );
        }
      } else {
        currentButtons = categories;
        selectedCategory = null;
        addMessage(
          "Бот: Выберите наиболее подходящую тему.",
          isBotMessage: true,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: Text("Чат с поддержкой")),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                ListView.builder(
                  controller: _scrollController,
                  itemCount: chatMessages.length,
                  itemBuilder: (context, index) {
                    final message = chatMessages[index];
                    final msgText = message['text'];
                    final msgTime = message['time'] as DateTime;
                    final isFromUser = msgText.startsWith("Пользователь:");
                    final isOperator = msgText.startsWith("Оператор:");
                    final cleanText = msgText
                        .replaceFirst("Бот: ", "")
                        .replaceFirst("Пользователь: ", "")
                        .replaceFirst("Оператор: ", "");
                    final timeText =
                        "${msgTime.hour}:${msgTime.minute.toString().padLeft(2, '0')}";
                    final isReply = message['isReply'] == true;
                    final replyToText =
                        message['replyToText']?.toString() ?? '';

                    return Align(
                      alignment:
                          isFromUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.8,
                        ),
                        child: Container(
                          margin: EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 8,
                          ),
                          padding: EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color:
                                isFromUser
                                    ? (isDarkMode
                                        ? Colors.blue[700]
                                        : Colors.blue[100])
                                    : (isDarkMode
                                        ? Colors.grey[800]
                                        : Colors.grey[200]),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Builder(
                            builder: (context) {
                              // Проверяем, помещается ли время в последнюю строку
                              final textWidth = _calculateTextWidth(
                                cleanText,
                                context,
                              );
                              final timeWidth = _calculateTextWidth(
                                timeText,
                                context,
                              );
                              final maxWidth =
                                  MediaQuery.of(context).size.width * 0.8 - 24;
                              final lastLineHasSpace =
                                  (textWidth % maxWidth) + timeWidth + 8 <
                                  maxWidth;

                              return Column(
                                crossAxisAlignment:
                                    isFromUser
                                        ? CrossAxisAlignment.end
                                        : CrossAxisAlignment.start,
                                children: [
                                  if (isReply && replyToText.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Container(
                                        padding: EdgeInsets.only(left: 8),
                                        decoration: BoxDecoration(
                                          border: Border(
                                            left: BorderSide(
                                              color:
                                                  isDarkMode
                                                      ? Colors.grey[500]!
                                                      : Colors.grey[400]!,
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          replyToText,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color:
                                                isDarkMode
                                                    ? Colors.white70
                                                    : Colors.black54,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          maxLines: 1,
                                        ),
                                      ),
                                    ),
                                  RichText(
                                    text: TextSpan(
                                      style: TextStyle(
                                        fontSize: 16,
                                        color:
                                            isFromUser
                                                ? (isDarkMode
                                                    ? Colors.white
                                                    : Colors.black87)
                                                : (isDarkMode
                                                    ? Colors.white70
                                                    : Colors.black87),
                                      ),
                                      children: [
                                        TextSpan(text: cleanText),
                                        TextSpan(
                                          text: "  $timeText",
                                          style: TextStyle(
                                            fontSize: 12,
                                            color:
                                                isFromUser
                                                    ? (isDarkMode
                                                        ? Colors.white54
                                                        : Colors.black54)
                                                    : (isDarkMode
                                                        ? Colors.white60
                                                        : Colors.black45),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (!_isAtBottom && chatMessages.isNotEmpty)
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: GestureDetector(
                      onTap: _scrollToBottom,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior:
                            Clip.none, // Разрешаем виджетам выходить за границы Stack
                        children: [
                          // Основной круг с иконкой стрелки
                          CircleAvatar(
                            radius: 25,
                            backgroundColor:
                                isDarkMode
                                    ? Colors.grey[800]
                                    : Colors.grey[300],
                            child: Icon(
                              Icons.arrow_downward,
                              color:
                                  isDarkMode
                                      ? Colors.blue[900]
                                      : Colors.blue[200],
                            ),
                          ),
                          // Кружок с числом новых сообщений (если они есть)
                          if (_newMessagesCount > 0)
                            Positioned(
                              top: -8,
                              right: 0,
                              child: Container(
                                padding: EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color:
                                      isDarkMode
                                          ? Colors.blue[900]
                                          : Colors.blue[200], // Цвет фона
                                  borderRadius: BorderRadius.circular(
                                    10,
                                  ), // Круглый кружок
                                ),
                                constraints: BoxConstraints(
                                  minWidth: 20, // Минимальная ширина
                                  minHeight: 20, // Минимальная высота
                                ),
                                child: Center(
                                  child: Text(
                                    "$_newMessagesCount",
                                    style: TextStyle(
                                      fontSize: 12, // Размер текста
                                      fontWeight:
                                          FontWeight.bold, // Жирный шрифт
                                      color: Colors.white, // Цвет текста
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          if (_stateHistory.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 8.0,
                vertical: 4.0,
              ),
              child: ElevatedButton(
                onPressed: goBack,
                child: Text("← Назад", style: TextStyle(color: Colors.blue)),
                style: ElevatedButton.styleFrom(
                  foregroundColor: Colors.blue,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  side: BorderSide(color: Colors.blue, width: 1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children:
                  currentButtons.map((item) {
                    // if (showInputField && item['firebase'] == true) {
                    //   return SizedBox.shrink();
                    // }
                    return ElevatedButton(
                      onPressed: () => handleButtonPress(item),
                      child: Text(
                        item['category'] ?? item['name'] ?? item['question'],
                        style: TextStyle(color: Colors.blue),
                      ),
                      style: ElevatedButton.styleFrom(
                        foregroundColor: Colors.blue,
                        backgroundColor: Colors.transparent,
                        elevation: 0,
                        side: BorderSide(color: Colors.blue, width: 1),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ),
          // SizedBox(height: 16),
        ],
      ),
    );
  }

  double _calculateTextWidth(String text, BuildContext context) {
    final textPainter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: 16)),
      textDirection: TextDirection.ltr,
    )..layout();
    return textPainter.width;
  }
}
