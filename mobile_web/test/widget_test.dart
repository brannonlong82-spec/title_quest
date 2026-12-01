import 'package:flutter_test/flutter_test.dart';
import 'package:title_quest/main.dart';
void main() { testWidgets('App boots', (tester) async { await tester.pumpWidget(const TitleQuestApp()); }); }
