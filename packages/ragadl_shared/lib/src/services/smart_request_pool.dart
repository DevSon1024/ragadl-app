import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

/// Normalizes a scrape URL into a canonical cache and deduplication key.
String canonicalizeScrapeUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return '';

  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return trimmed;
  }

  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();

  var path = uri.path;
  if (path.length > 1 && path.endsWith('/') && !uri.hasQuery) {
    path = path.replaceFirst(RegExp(r'/+$'), '');
    if (path.isEmpty) path = '/';
  }

  final shouldDropPort =
      (scheme == 'http' && uri.port == 80) ||
      (scheme == 'https' && uri.port == 443) ||
      !uri.hasPort;

  final normalized = Uri(
    scheme: scheme,
    userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
    host: host,
    port: shouldDropPort ? null : uri.port,
    path: path,
    query: uri.hasQuery ? uri.query : null,
  );

  return normalized.toString();
}

/// Result emitted progressively for a single item processed by [SmartRequestPool].
class PoolItemResult<T> {
  final int index;
  final String key;
  final T? value;
  final Object? error;
  final bool isCancelled;

  const PoolItemResult._({
    required this.index,
    required this.key,
    this.value,
    this.error,
    this.isCancelled = false,
  });

  const PoolItemResult.success({
    required int index,
    required String key,
    required T value,
  }) : this._(index: index, key: key, value: value);

  const PoolItemResult.failure({
    required int index,
    required String key,
    required Object error,
  }) : this._(index: index, key: key, error: error);

  const PoolItemResult.cancelled({
    required int index,
    required String key,
  }) : this._(index: index, key: key, isCancelled: true);

  bool get isSuccess => value != null && error == null && !isCancelled;
}

/// Bounded-concurrency worker pool with cancellation, in-flight deduplication,
/// per-item timeouts, and progressive stream emission.
class SmartRequestPool {
  final int maxConcurrency;
  final Duration itemTimeout;

  final Map<String, Future<dynamic>> _inFlight = {};

  SmartRequestPool({
    int maxConcurrency = 4,
    this.itemTimeout = const Duration(seconds: 8),
  }) : maxConcurrency = maxConcurrency.clamp(1, 8);

  /// Runs [task] across [keys] using at most [maxConcurrency] concurrent workers
  /// and emits each [PoolItemResult] as soon as it finishes.
  Stream<PoolItemResult<T>> runStream<T>({
    required List<String> keys,
    required Future<T> Function(String key, CancelToken cancelToken) task,
    CancelToken? cancelToken,
    int? maxConcurrency,
    Duration? itemTimeout,
  }) {
    final effectiveConcurrency =
        (maxConcurrency ?? this.maxConcurrency).clamp(1, 8);
    final effectiveTimeout = itemTimeout ?? this.itemTimeout;
    final token = cancelToken ?? CancelToken();

    var completed = false;
    late final StreamController<PoolItemResult<T>> controller;
    controller = StreamController<PoolItemResult<T>>(
      onCancel: () {
        if (!completed && !token.isCancelled) {
          token.cancel('Stream subscription cancelled');
        }
      },
    );

    if (keys.isEmpty || token.isCancelled) {
      scheduleMicrotask(() {
        if (!controller.isClosed) {
          controller.close();
        }
      });
      return controller.stream;
    }

    var nextIndex = 0;
    final workerCount = min(effectiveConcurrency, keys.length);

    Future<void> runWorker() async {
      while (!token.isCancelled && !controller.isClosed) {
        if (nextIndex >= keys.length) break;
        final currentIndex = nextIndex++;
        final rawKey = keys[currentIndex];
        final dedupeKey = canonicalizeScrapeUrl(rawKey);

        try {
          final result = await _runDeduplicated<T>(
            dedupeKey: dedupeKey.isEmpty ? rawKey : dedupeKey,
            execute: () => task(rawKey, token).timeout(effectiveTimeout),
          );
          if (!controller.isClosed) {
            if (token.isCancelled) {
              controller.add(
                PoolItemResult.cancelled(index: currentIndex, key: rawKey),
              );
            } else {
              controller.add(
                PoolItemResult.success(
                  index: currentIndex,
                  key: rawKey,
                  value: result,
                ),
              );
            }
          }
        } on DioException catch (e) {
          if (CancelToken.isCancel(e) || token.isCancelled) {
            // Stop pulling new work on cancellation; emit nothing bogus.
            break;
          }
          if (!controller.isClosed) {
            controller.add(
              PoolItemResult.failure(
                index: currentIndex,
                key: rawKey,
                error: e,
              ),
            );
          }
        } catch (e) {
          if (token.isCancelled) {
            break;
          }
          if (!controller.isClosed) {
            controller.add(
              PoolItemResult.failure(
                index: currentIndex,
                key: rawKey,
                error: e,
              ),
            );
          }
        }
      }
    }

    Future.wait(List.generate(workerCount, (_) => runWorker())).whenComplete(() {
      completed = true;
      if (!controller.isClosed) {
        controller.close();
      }
    });

    return controller.stream;
  }

  Future<T> _runDeduplicated<T>({
    required String dedupeKey,
    required Future<T> Function() execute,
  }) {
    final existing = _inFlight[dedupeKey];
    if (existing != null) {
      return existing.then((value) => value as T);
    }

    final future = execute();
    _inFlight[dedupeKey] = future;
    return future.whenComplete(() {
      if (identical(_inFlight[dedupeKey], future)) {
        _inFlight.remove(dedupeKey);
      }
    });
  }
}
