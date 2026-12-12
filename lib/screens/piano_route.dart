import 'package:flutter/material.dart';

import 'piano_screen.dart';

Future<void> openPiano(BuildContext context) => Navigator.of(
  context,
).push<void>(MaterialPageRoute(builder: (_) => const PianoPage()));
