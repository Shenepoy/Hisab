import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Fold two [AsyncValue]s the same way profile and analytics do.
AsyncValue<R> combineAsync2<A, B, R>(
  AsyncValue<A> a,
  AsyncValue<B> b,
  R Function(A a, B b) combine,
) {
  if (a.hasError) {
    return AsyncValue.error(a.error!, a.stackTrace ?? StackTrace.current);
  }
  if (b.hasError) {
    return AsyncValue.error(b.error!, b.stackTrace ?? StackTrace.current);
  }
  if (!a.hasValue || !b.hasValue) {
    return const AsyncValue.loading();
  }
  return AsyncValue.data(combine(a.value as A, b.value as B));
}

/// Fold five [AsyncValue]s without nested `when()` trees.
AsyncValue<R> combineAsync5<A, B, C, D, E, R>(
  AsyncValue<A> a,
  AsyncValue<B> b,
  AsyncValue<C> c,
  AsyncValue<D> d,
  AsyncValue<E> e,
  R Function(A a, B b, C c, D d, E e) combine,
) {
  if (a.hasError) {
    return AsyncValue.error(a.error!, a.stackTrace ?? StackTrace.current);
  }
  if (b.hasError) {
    return AsyncValue.error(b.error!, b.stackTrace ?? StackTrace.current);
  }
  if (c.hasError) {
    return AsyncValue.error(c.error!, c.stackTrace ?? StackTrace.current);
  }
  if (d.hasError) {
    return AsyncValue.error(d.error!, d.stackTrace ?? StackTrace.current);
  }
  if (e.hasError) {
    return AsyncValue.error(e.error!, e.stackTrace ?? StackTrace.current);
  }
  if (!a.hasValue || !b.hasValue || !c.hasValue || !d.hasValue || !e.hasValue) {
    return const AsyncValue.loading();
  }
  return AsyncValue.data(
    combine(
      a.value as A,
      b.value as B,
      c.value as C,
      d.value as D,
      e.value as E,
    ),
  );
}
