import 'package:flutter/material.dart';
import 'features/shell/title_quest_shell.dart';

void main() {
  runApp(const TitleQuestApp());
}

class TitleQuestApp extends StatefulWidget {
  const TitleQuestApp({super.key});

  @override
  State<TitleQuestApp> createState() => _TitleQuestAppState();
}

class _TitleQuestAppState extends State<TitleQuestApp> {
  bool _outdoorMode = false;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1E3A8A),
        surface: _outdoorMode ? Colors.white : const Color(0xFFF8FAFC),
      ),
      cardTheme: CardThemeData(
        elevation: _outdoorMode ? 0 : 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: _outdoorMode ? Colors.black : const Color(0xFFE2E8F0),
            width: _outdoorMode ? 2.0 : 1.0,
          ),
        ),
      ),
    );

    return MaterialApp(
      title: 'Title Quest',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: TitleQuestShell(
        outdoorMode: _outdoorMode,
        onToggleOutdoorMode: () => setState(() => _outdoorMode = !_outdoorMode),
      ),
    );
  }
}