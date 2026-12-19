import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// App-wide light/dark ThemeMode controller.
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.light);
