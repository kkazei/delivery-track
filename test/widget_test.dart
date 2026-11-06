import 'package:delivery_track/models/delivery.dart';
import 'package:delivery_track/widgets/animated_item_list.dart';
import 'package:delivery_track/widgets/fade_through_stack.dart';
import 'package:delivery_track/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('SummaryCard counts up to total, amount and fees',
      (tester) async {
    Widget card(DeliveryTotals totals) => MaterialApp(
          home: Scaffold(body: SummaryCard(title: 'Today', totals: totals)),
        );

    await tester.pumpWidget(
        card(const DeliveryTotals(count: 3, amount: 105000, fee: 12000)));
    // Mid-animation the total is still counting.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('₱1,170.00'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('3 deliveries'), findsOneWidget);
    expect(find.text('₱1,170.00'), findsOneWidget);
    expect(find.text('₱1,050.00'), findsOneWidget);
    expect(find.text('₱120.00'), findsOneWidget);

    // Changing the totals animates to the new values.
    await tester.pumpWidget(
        card(const DeliveryTotals(count: 4, amount: 125000, fee: 15000)));
    await tester.pumpAndSettle();
    expect(find.text('₱1,400.00'), findsOneWidget);
  });

  testWidgets('AnimatedItemList adds and collapses rows', (tester) async {
    Widget list(List<String> ids) => MaterialApp(
          home: Scaffold(
            body: AnimatedItemList(
              items: [for (final id in ids) AnimatedItem(id, Text(id))],
            ),
          ),
        );

    await tester.pumpWidget(list(['a', 'b', 'c']));
    await tester.pumpAndSettle();
    expect(find.text('b'), findsOneWidget);

    // Removed row stays briefly while it collapses, then is gone.
    await tester.pumpWidget(list(['a', 'c', 'd']));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('b'), findsOneWidget);
    expect(find.text('d'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('b'), findsNothing);
    expect(find.text('a'), findsOneWidget);
    expect(find.text('d'), findsOneWidget);
  });

  testWidgets('FadeThroughStack keeps page state across tab switches',
      (tester) async {
    Widget stack(int index) => MaterialApp(
          home: Scaffold(
            body: FadeThroughStack(
              index: index,
              children: const [
                _Counter(key: ValueKey('p0')),
                Text('page two'),
              ],
            ),
          ),
        );

    await tester.pumpWidget(stack(0));
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    expect(find.text('count 1'), findsOneWidget);

    await tester.pumpWidget(stack(1));
    await tester.pumpAndSettle();
    expect(find.text('page two'), findsOneWidget);
    expect(find.text('count 1'), findsNothing); // offstage

    await tester.pumpWidget(stack(0));
    await tester.pumpAndSettle();
    expect(find.text('count 1'), findsOneWidget);
  });
}

class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Center(
        child: ElevatedButton(
          onPressed: () => setState(() => _count++),
          child: Text('count $_count'),
        ),
      );
}
