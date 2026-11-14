import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab/features/expenses/routes.dart';

void main() {
  test('expense detail is a direct route without a nested shell navigator', () {
    final groupExpensesRoute = getExpenseRoutes()
        .whereType<GoRoute>()
        .singleWhere((route) => route.path == '/groups/:id/expenses');

    expect(groupExpensesRoute.routes, hasLength(1));
    final detailRoute = groupExpensesRoute.routes.single;
    expect(detailRoute, isA<GoRoute>());
    expect((detailRoute as GoRoute).path, ':eid');
  });
}
