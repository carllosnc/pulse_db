import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_db/pulse_db.dart';

class _TestWidget extends StatefulWidget {
  final String? dbPath;
  final void Function(Object, StackTrace?)? onError;

  const _TestWidget({this.dbPath, this.onError});

  @override
  State<_TestWidget> createState() => _TestWidgetState();
}

class _TestWidgetState extends State<_TestWidget> with PulseDbMixin {
  @override
  void initState() {
    super.initState();
    initDb(path: widget.dbPath, onError: widget.onError);
  }

  @override
  Widget build(BuildContext context) {
    if (initError != null) {
      return Text('Error: $initError');
    }
    if (!dbReady) {
      return const Text('Loading...');
    }
    return const Text('Ready');
  }
}

void main() {
  group('PulseDbMixin error recovery', () {
    Widget wrap(Widget w) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(data: const MediaQueryData(), child: w),
    );

    testWidgets('initError is null on successful init', (tester) async {
      await tester.pumpWidget(wrap(_TestWidget(dbPath: ':memory:')));

      expect(find.text('Loading...'), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.text('Ready'), findsOneWidget);
      final state = tester.state<_TestWidgetState>(find.byType(_TestWidget));
      expect(state.initError, isNull);
      expect(state.dbReady, true);
    });

    testWidgets('initError is set on failed init', (tester) async {
      await tester.pumpWidget(
        wrap(_TestWidget(dbPath: '/invalid/path/db.sqlite')),
      );

      await tester.pumpAndSettle();

      expect(find.textContaining('Error:'), findsOneWidget);
      final state = tester.state<_TestWidgetState>(find.byType(_TestWidget));
      expect(state.initError, isNotNull);
      expect(state.dbReady, false);
    });

    testWidgets('onError callback is invoked on failure', (tester) async {
      Object? capturedError;
      StackTrace? capturedStack;

      await tester.pumpWidget(
        wrap(
          _TestWidget(
            dbPath: '/invalid/path/db.sqlite',
            onError: (e, s) {
              capturedError = e;
              capturedStack = s;
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(capturedError, isNotNull);
      expect(capturedStack, isNotNull);
    });

    testWidgets('use() clears initError', (tester) async {
      await tester.pumpWidget(
        wrap(_TestWidget(dbPath: '/invalid/path/db.sqlite')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Error:'), findsOneWidget);

      final state = tester.state<_TestWidgetState>(find.byType(_TestWidget));
      final goodDb = PulseDb();
      goodDb.open(path: ':memory:');
      state.use(goodDb);

      await tester.pumpAndSettle();

      expect(state.initError, isNull);
      expect(state.dbReady, true);
      expect(find.text('Ready'), findsOneWidget);

      goodDb.close();
    });

    testWidgets('dbReady stays false after error', (tester) async {
      await tester.pumpWidget(
        wrap(_TestWidget(dbPath: '/invalid/path/db.sqlite')),
      );
      await tester.pumpAndSettle();

      final state = tester.state<_TestWidgetState>(find.byType(_TestWidget));
      expect(state.dbReady, false);
    });
  });
}
