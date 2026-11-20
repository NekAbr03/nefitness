import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ne_fitness/data/models/enums.dart';
import 'package:ne_fitness/data/models/food_entry.dart';
import 'package:ne_fitness/data/models/nutrition_facts.dart';
import 'package:ne_fitness/ui/dashboard/widgets/meal_section.dart';

void main() {
  testWidgets('еду можно перетащить за три точки в другой приём', (
    tester,
  ) async {
    final entry = FoodEntry.create(
      consumedAt: DateTime(2026, 11, 21, 9),
      mealType: MealType.breakfast,
      name: 'Блины',
      grams: 200,
      facts: const NutritionFacts(kcal: 300),
    );
    var moved = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              MealSection(
                meal: MealType.breakfast,
                entries: [entry],
                onAdd: () {},
                onEdit: (_) {},
                onDelete: (_) {},
              ),
              DragTarget<FoodEntry>(
                key: const ValueKey('lunch-target'),
                onWillAcceptWithDetails: (_) => true,
                onAcceptWithDetails: (_) => moved = true,
                builder: (context, candidate, rejected) => MealSection(
                  meal: MealType.lunch,
                  entries: const [],
                  highlighted: candidate.isNotEmpty,
                  onAdd: () {},
                  onEdit: (_) {},
                  onDelete: (_) {},
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final handle = find.byIcon(Icons.more_vert).first;
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('lunch-target'))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(moved, isTrue);
  });
}
