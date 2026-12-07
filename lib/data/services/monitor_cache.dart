import 'dart:collection';

/// Bounded in-memory LRU + TTL cache with in-flight request coalescing.
class MemoryTtlCache<K, V> {
  MemoryTtlCache({
    this.defaultTtl = const Duration(seconds: 60),
    this.maxEntries = 200,
  });

  final Duration defaultTtl;
  final int maxEntries;
  final LinkedHashMap<K, _CacheEntry<V>> _store = LinkedHashMap();
  final Map<K, Future<V>> _inFlight = {};

  V? get(K key) {
    final entry = _store.remove(key);
    if (entry == null) return null;
    if (DateTime.now().isAfter(entry.expiresAt)) {
      return null;
    }
    // Re-insert at tail to maintain LRU order.
    _store[key] = entry;
    return entry.value;
  }

  void set(K key, V value, {Duration? ttl}) {
    _store.remove(key);
    while (_store.length >= maxEntries) {
      _store.remove(_store.keys.first);
    }
    _store[key] = _CacheEntry(
      value: value,
      expiresAt: DateTime.now().add(ttl ?? defaultTtl),
    );
  }

  void invalidate(K key) => _store.remove(key);

  void invalidateWhere(bool Function(K key) predicate) {
    _store.removeWhere((k, _) => predicate(k));
  }

  void clear() {
    _store.clear();
    _inFlight.clear();
  }

  int get length => _store.length;

  /// Returns cached value if fresh, or coalesces concurrent loads for [key].
  Future<V> getOrLoad(
    K key,
    Future<V> Function() loader, {
    bool forceRefresh = false,
    Duration? ttl,
  }) async {
    if (!forceRefresh) {
      final cached = get(key);
      if (cached != null) return cached;
    } else {
      invalidate(key);
    }

    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = loader().then((value) {
      set(key, value, ttl: ttl);
      return value;
    }).whenComplete(() {
      _inFlight.remove(key);
    });

    _inFlight[key] = future;
    return future;
  }
}

class _CacheEntry<V> {
  const _CacheEntry({required this.value, required this.expiresAt});

  final V value;
  final DateTime expiresAt;
}
