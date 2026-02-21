import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class PianoWebScreen extends StatefulWidget {
  const PianoWebScreen({super.key});

  @override
  State<PianoWebScreen> createState() => _PianoWebScreenState();
}

class _PianoWebScreenState extends State<PianoWebScreen> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();

    _controller =
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..loadRequest(Uri.parse('https://www.musicca.com/piano'));
  }

  /// 🔇 Жёстко останавливаем весь звук
  Future<void> _stopAllAudio() async {
    try {
      await _controller.runJavaScript('''
        (function () {
          // Остановить HTMLAudio / Video
          document.querySelectorAll('audio, video').forEach(el => {
            el.pause();
            el.currentTime = 0;
            el.muted = true;
          });

          // Остановить WebAudio API
          if (window.AudioContext || window.webkitAudioContext) {
            try {
              const ctx = new (window.AudioContext || window.webkitAudioContext)();
              ctx.suspend();
              ctx.close();
            } catch (e) {}
          }

          // На всякий случай — глобальный mute
          document.body.querySelectorAll('*').forEach(el => {
            if (el.muted !== undefined) el.muted = true;
          });
        })();
      ''');

      // 💣 Самый надёжный финальный удар
      await _controller.loadRequest(Uri.parse('about:blank'));
    } catch (_) {
      // игнорируем — WebView мог уже быть уничтожен
    }
  }

  @override
  void dispose() {
    _stopAllAudio();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        await _stopAllAudio();
        return true;
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Пианино'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              await _stopAllAudio();
              if (mounted) Navigator.pop(context);
            },
          ),
        ),
        body: WebViewWidget(controller: _controller),
      ),
    );
  }
}
