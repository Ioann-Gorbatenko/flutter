import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppTheme { light, dark }

class ThemeProvider with ChangeNotifier {
  AppTheme _currentTheme = AppTheme.light;

  // Геттер для текущей темы
  AppTheme get currentTheme => _currentTheme;

  // Геттер для получения ThemeData в зависимости от текущей темы
  ThemeData get themeData {
    return _currentTheme == AppTheme.dark ? _darkTheme : _lightTheme;
  }

  // Светлая тема
  final ThemeData _lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF0D47A1), // ТЕМНО-СИНИЙ
      brightness: Brightness.light,
    ),
  ).copyWith(
    // Основные цвета
    primaryColor: Color(0xFF6C63FF), // Лиловый (акцентный цвет)
    hintColor: Color(0xFF00C569), // Зеленый (дополнительный акцент)
    scaffoldBackgroundColor: Color(0xFFF5F5F5), // Светло-серый фон
    cardColor: Colors.white, // Белые карточки
    dividerColor: Colors.grey[300], // Цвет разделителей
    // AppBar
    appBarTheme: AppBarTheme(
      color: Colors.white, // Белый фон AppBar
      elevation: 0, // Убираем тень
      iconTheme: IconThemeData(color: Colors.black87), // Цвет иконок
      titleTextStyle: TextStyle(
        color: Colors.black87, // Цвет текста
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    ),

    // Текст
    textTheme: ThemeData.light(useMaterial3: true).textTheme.copyWith(
      bodyLarge: TextStyle(
        color: Colors.black87,
        fontSize: 16,
      ), // Основной текст
      bodyMedium: TextStyle(
        color: Colors.black87,
        fontSize: 14,
      ), // Вторичный текст
      titleLarge: TextStyle(
        color: Colors.black87,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ), // Заголовки
      titleMedium: TextStyle(
        color: Colors.grey[700],
        fontSize: 16,
      ), // Подзаголовки
      labelLarge: const TextStyle(
        color: Colors.black87,
        fontSize: 16,
      ), // Текст кнопок
    ),

    // Кнопки
    buttonTheme: ButtonThemeData(
      buttonColor: Color(0xFF6C63FF), // Цвет кнопок
      textTheme: ButtonTextTheme.primary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12), // Закругленные углы
      ),
    ),

    // FloatingActionButton
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Color(0xFF6C63FF), // Цвет FAB
      elevation: 2,
    ),

    // Диалоги
    dialogTheme: DialogTheme(
      backgroundColor: Colors.white, // Фон диалогов
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16), // Закругленные углы
      ),
    ),

    // InputFields (TextField)
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.grey[100], // Фон поля ввода
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none, // Убираем границу
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Color(0xFF6C63FF),
          width: 2,
        ), // Акцентная граница
      ),
      labelStyle: TextStyle(color: Colors.grey[700]), // Цвет текста метки
      hintStyle: TextStyle(color: Colors.grey[700]), // Цвет текста подсказки
    ),

    // Иконки
    iconTheme: IconThemeData(
      color: Colors.black87, // Цвет иконок
    ),

    // Карточки
    cardTheme: CardTheme(
      elevation: 4, // Тень карточки
      margin: EdgeInsets.all(8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16), // Закругленные углы
      ),
    ),
  );

  //темная тема
  final ThemeData _darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF0D47A1), // ТЕМНО-СИНИЙ
      brightness: Brightness.dark,
    ),
  ).copyWith(
    // Основные цвета
    primaryColor: Color(0xFF6C63FF), // Фиолетовый (акцентный цвет)
    hintColor: Color(0xFF03DAC6), // Бирюзовый (дополнительный акцент)
    scaffoldBackgroundColor: Color(0xFF0A0E21), // Глубокий темный фон
    cardColor: Color(0xFF1D1E33).withOpacity(0.8), // Полупрозрачные карточки
    dividerColor: Colors.grey[700], // Цвет разделителей
    // AppBar
    appBarTheme: AppBarTheme(
      color: Color(0xFF1D1E33), // Темный фон AppBar
      elevation: 0, // Убираем тень
      iconTheme: IconThemeData(color: Colors.white), // Цвет иконок
      titleTextStyle: TextStyle(
        color: Colors.white, // Цвет текста
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    ),

    // Текст
    textTheme: ThemeData.dark(useMaterial3: true).textTheme.copyWith(
      bodyLarge: TextStyle(color: Colors.white, fontSize: 16), // Основной текст
      bodyMedium: TextStyle(
        color: Colors.white,
        fontSize: 14,
      ), // Вторичный текст
      titleLarge: TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ), // Заголовки
      titleMedium: TextStyle(
        color: Colors.grey[300],
        fontSize: 16,
      ), // Подзаголовки
      labelLarge: TextStyle(color: Colors.white, fontSize: 16), // Текст кнопок
    ),

    // Кнопки
    buttonTheme: ButtonThemeData(
      buttonColor: Color(0xFF6C63FF), // Цвет кнопок
      textTheme: ButtonTextTheme.primary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12), // Закругленные углы
      ),
    ),

    // FloatingActionButton
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Color(0xFF6C63FF), // Цвет FAB
      elevation: 2,
    ),

    // Диалоги
    dialogTheme: DialogTheme(
      backgroundColor: Color(0xFF1D1E33), // Фон диалогов
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16), // Закругленные углы
      ),
    ),

    // InputFields (TextField)
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Color(0xFF2C2C2C), // Фон поля ввода
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none, // Убираем границу
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Color(0xFF6C63FF),
          width: 2,
        ), // Акцентная граница
      ),
      labelStyle: TextStyle(color: Colors.grey[300]), // Цвет текста метки
      hintStyle: TextStyle(color: Colors.grey[300]), // Цвет текста подсказки
    ),

    // Иконки
    iconTheme: IconThemeData(
      color: Colors.white, // Цвет иконок
    ),

    // Карточки
    cardTheme: CardTheme(
      elevation: 2,
      margin: EdgeInsets.all(8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16), // Закругленные углы
      ),
    ),
  );

  // Переключение темы
  void toggleTheme() {
    _currentTheme =
        _currentTheme == AppTheme.light ? AppTheme.dark : AppTheme.light;
    _saveThemeToPrefs();
    notifyListeners(); // Уведомление всех зависимых виджетов
  }

  // Сохранение темы в SharedPreferences
  Future<void> _saveThemeToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    prefs.setInt('theme', _currentTheme.index);
  }

  // Загрузка темы из SharedPreferences
  Future<void> loadThemeFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getInt('theme');
    if (savedTheme != null) {
      _currentTheme = AppTheme.values[savedTheme];
      notifyListeners();
    }
  }
}
