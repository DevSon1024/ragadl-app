import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/utils/celebrity_utils.dart';
import '../../logic/gallery_cache_service.dart';
import '../../logic/gallery_repository.dart';
import '../../logic/gallery_scraper.dart';
import '../../utils/gallery_utils.dart';

@immutable
class GalleryLinksParam {
  final String celebrityName;
  final String profileUrl;
  final String? thumbnailUrl;

  const GalleryLinksParam({
    required this.celebrityName,
    required this.profileUrl,
    this.thumbnailUrl,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GalleryLinksParam &&
          runtimeType == other.runtimeType &&
          celebrityName == other.celebrityName &&
          profileUrl == other.profileUrl &&
          thumbnailUrl == other.thumbnailUrl;

  @override
  int get hashCode =>
      celebrityName.hashCode ^ profileUrl.hashCode ^ thumbnailUrl.hashCode;
}

enum GallerySlotStatus { loading, loaded, failed }

@immutable
class GallerySlot {
  final String url;
  final GallerySlotStatus status;
  final GalleryItem? item;
  final String? errorMessage;

  const GallerySlot._({
    required this.url,
    required this.status,
    this.item,
    this.errorMessage,
  });

  const GallerySlot.loading(String url)
      : this._(url: url, status: GallerySlotStatus.loading);

  const GallerySlot.loaded(String url, GalleryItem item)
      : this._(url: url, status: GallerySlotStatus.loaded, item: item);

  const GallerySlot.failed(String url, {String? errorMessage})
      : this._(
          url: url,
          status: GallerySlotStatus.failed,
          errorMessage: errorMessage,
        );
}

@immutable
class GalleryLinksState {
  final List<String> allGalleryUrls;
  final List<String> filteredUrls;
  final List<GallerySlot> pageSlots;
  final Set<String> favoriteUrls;
  final Map<String, String> urlToCodeMap;
  final int currentPage;
  final int itemsPerPage;
  final bool isStreamingPage;
  final bool isRefreshing;
  final bool isCelebrityFavorite;
  final bool isNavigating;

  const GalleryLinksState({
    required this.allGalleryUrls,
    required this.filteredUrls,
    required this.pageSlots,
    required this.favoriteUrls,
    required this.urlToCodeMap,
    required this.currentPage,
    this.itemsPerPage = 30,
    this.isStreamingPage = false,
    this.isRefreshing = false,
    required this.isCelebrityFavorite,
    required this.isNavigating,
  });

  int get totalPages =>
      filteredUrls.isEmpty ? 0 : (filteredUrls.length / itemsPerPage).ceil();

  int get loadedCount =>
      pageSlots.where((s) => s.status == GallerySlotStatus.loaded).length;

  int get loadingCount =>
      pageSlots.where((s) => s.status == GallerySlotStatus.loading).length;

  bool get hasAnyVisibleSlots => pageSlots.isNotEmpty;

  List<String> get currentPageUrls => slicePageUrls(filteredUrls, currentPage);

  List<String> slicePageUrls(List<String> urls, int page) {
    if (urls.isEmpty || page < 1) return const [];
    final startIndex = (page - 1) * itemsPerPage;
    if (startIndex >= urls.length) return const [];
    final endIndex = min(startIndex + itemsPerPage, urls.length);
    return urls.sublist(startIndex, endIndex);
  }

  GalleryLinksState copyWith({
    List<String>? allGalleryUrls,
    List<String>? filteredUrls,
    List<GallerySlot>? pageSlots,
    Set<String>? favoriteUrls,
    Map<String, String>? urlToCodeMap,
    int? currentPage,
    bool? isStreamingPage,
    bool? isRefreshing,
    bool? isCelebrityFavorite,
    bool? isNavigating,
  }) {
    return GalleryLinksState(
      allGalleryUrls: allGalleryUrls ?? this.allGalleryUrls,
      filteredUrls: filteredUrls ?? this.filteredUrls,
      pageSlots: pageSlots ?? this.pageSlots,
      favoriteUrls: favoriteUrls ?? this.favoriteUrls,
      urlToCodeMap: urlToCodeMap ?? this.urlToCodeMap,
      currentPage: currentPage ?? this.currentPage,
      itemsPerPage: itemsPerPage,
      isStreamingPage: isStreamingPage ?? this.isStreamingPage,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isCelebrityFavorite: isCelebrityFavorite ?? this.isCelebrityFavorite,
      isNavigating: isNavigating ?? this.isNavigating,
    );
  }
}

final galleryLinksViewModelProvider = AsyncNotifierProvider.family
    .autoDispose<GalleryLinksViewModel, GalleryLinksState, GalleryLinksParam>(
  () => GalleryLinksViewModel(),
);

class GalleryLinksViewModel
    extends AutoDisposeFamilyAsyncNotifier<GalleryLinksState, GalleryLinksParam> {
  CancelToken? _profileCancelToken;
  CancelToken? _pageCancelToken;
  StreamSubscription<GalleryPageStreamEvent>? _pageStreamSub;
  int _loadGeneration = 0;
  bool _isDisposed = false;

  @override
  FutureOr<GalleryLinksState> build(GalleryLinksParam arg) async {
    _isDisposed = false;
    ref.onDispose(() {
      _isDisposed = true;
      _cancelAllLoads();
    });

    final cacheService = ref.watch(galleryCacheServiceProvider);
    final isCelebrityFavorite = await cacheService.isCelebrityInFavorites(
      arg.celebrityName,
      arg.profileUrl,
    );
    final favoriteUrls = await cacheService.getFavoriteGalleryUrls(
      arg.celebrityName,
    );
    final cachedUrls = await cacheService.loadCachedUrls(arg.profileUrl);

    if (cachedUrls.isNotEmpty) {
      final urlToCodeMap = _precomputeUrlCodes(cachedUrls);
      final initialState = GalleryLinksState(
        allGalleryUrls: cachedUrls,
        filteredUrls: List<String>.from(cachedUrls),
        pageSlots: const [],
        favoriteUrls: favoriteUrls,
        urlToCodeMap: urlToCodeMap,
        currentPage: 1,
        isCelebrityFavorite: isCelebrityFavorite,
        isNavigating: false,
      );

      final page1Urls = initialState.slicePageUrls(cachedUrls, 1);
      final hydrated = await cacheService.hydrateUrls(page1Urls);
      final initialSlots = page1Urls
          .map(
            (u) => hydrated.cachedByUrl.containsKey(u)
                ? GallerySlot.loaded(u, hydrated.cachedByUrl[u]!)
                : GallerySlot.loading(u),
          )
          .toList(growable: false);

      final seededState = initialState.copyWith(
        pageSlots: initialSlots,
        isStreamingPage: hydrated.missingUrls.isNotEmpty,
      );

      scheduleMicrotask(() {
        if (_isDisposed || !state.hasValue) return;
        if (hydrated.missingUrls.isNotEmpty) {
          _startPageStream(seededState, targetPage: 1);
        }
        unawaited(_refreshProfileUrlsInBackground());
      });

      return seededState;
    }

    final emptyState = GalleryLinksState(
      allGalleryUrls: const [],
      filteredUrls: const [],
      pageSlots: const [],
      favoriteUrls: favoriteUrls,
      urlToCodeMap: const {},
      currentPage: 1,
      isCelebrityFavorite: isCelebrityFavorite,
      isNavigating: false,
    );

    return _fetchInitialProfile(emptyState);
  }

  void _cancelActivePageLoad() {
    _loadGeneration++;
    unawaited(_pageStreamSub?.cancel());
    _pageStreamSub = null;
    if (_pageCancelToken != null && !_pageCancelToken!.isCancelled) {
      _pageCancelToken!.cancel('Page load superseded');
    }
    _pageCancelToken = null;
  }

  void _cancelAllLoads() {
    _cancelActivePageLoad();
    if (_profileCancelToken != null && !_profileCancelToken!.isCancelled) {
      _profileCancelToken!.cancel('ViewModel disposed');
    }
    _profileCancelToken = null;
  }

  Map<String, String> _precomputeUrlCodes(List<String> urls) {
    final map = <String, String>{};
    for (final url in urls) {
      final galleryId = GalleryUtils.extractGalleryId(url);
      if (galleryId != null) {
        map[url] = galleryId;
      }
    }
    return map;
  }

  Future<GalleryLinksState> _fetchInitialProfile(
    GalleryLinksState baseState,
  ) async {
    _profileCancelToken?.cancel('Superseded');
    final token = _profileCancelToken = CancelToken();
    final repository = ref.read(galleryRepositoryProvider);

    final listing = await repository.fetchProfileListings(
      arg.profileUrl,
      cancelToken: token,
      forceRefresh: false,
    );
    if (_isDisposed || token.isCancelled) return baseState;

    final urls = listing.urls;
    final urlToCodeMap = _precomputeUrlCodes(urls);
    final updated = baseState.copyWith(
      allGalleryUrls: urls,
      filteredUrls: List<String>.from(urls),
      urlToCodeMap: urlToCodeMap,
      currentPage: 1,
    );

    final page1Urls = updated.slicePageUrls(urls, 1);
    final initialSlots = page1Urls
        .map(
          (u) => listing.seededItemsByUrl.containsKey(u)
              ? GallerySlot.loaded(u, listing.seededItemsByUrl[u]!)
              : GallerySlot.loading(u),
        )
        .toList(growable: false);

    final readyState = updated.copyWith(
      pageSlots: initialSlots,
      isStreamingPage: page1Urls.isNotEmpty,
    );

    scheduleMicrotask(() {
      if (_isDisposed || !state.hasValue) return;
      _startPageStream(readyState, targetPage: 1);
    });

    return readyState;
  }

  Future<void> _refreshProfileUrlsInBackground() async {
    if (_isDisposed) return;
    final repository = ref.read(galleryRepositoryProvider);
    final token = _profileCancelToken = CancelToken();

    try {
      final listing = await repository.fetchProfileListings(
        arg.profileUrl,
        cancelToken: token,
        forceRefresh: false,
      );
      if (_isDisposed || token.isCancelled || !state.hasValue || listing.fromCache) {
        return;
      }
      _applyDiffUrls(listing.urls);
    } catch (_) {
      // Background refresh failure keeps cached content intact.
    }
  }

  void _applyDiffUrls(List<String> freshUrls) {
    if (_isDisposed || !state.hasValue) return;
    final current = state.value!;
    if (listEquals(current.allGalleryUrls, freshUrls)) return;

    final urlToCodeMap = _precomputeUrlCodes(freshUrls);
    final nextTotalPages =
        freshUrls.isEmpty ? 1 : (freshUrls.length / current.itemsPerPage).ceil();
    final safePage = current.currentPage.clamp(1, nextTotalPages);

    final nextState = current.copyWith(
      allGalleryUrls: freshUrls,
      filteredUrls: List<String>.from(freshUrls),
      urlToCodeMap: urlToCodeMap,
      currentPage: safePage,
    );

    _startPageStream(nextState, targetPage: safePage, preserveLoaded: true);
  }

  void _startPageStream(
    GalleryLinksState baseState, {
    int? targetPage,
    bool preserveLoaded = false,
  }) {
    if (_isDisposed) return;
    _cancelActivePageLoad();

    final gen = _loadGeneration;
    final token = _pageCancelToken = CancelToken();
    final page = targetPage ?? baseState.currentPage;
    final pageUrls = baseState.slicePageUrls(baseState.filteredUrls, page);

    final existingByUrl = preserveLoaded
        ? {
            for (final slot in baseState.pageSlots)
              if (slot.status == GallerySlotStatus.loaded && slot.item != null)
                slot.url: slot.item!,
          }
        : const <String, GalleryItem>{};

    final initialSlots = pageUrls
        .map(
          (u) => existingByUrl.containsKey(u)
              ? GallerySlot.loaded(u, existingByUrl[u]!)
              : GallerySlot.loading(u),
        )
        .toList(growable: false);

    final streamingState = baseState.copyWith(
      currentPage: page,
      pageSlots: initialSlots,
      isStreamingPage: pageUrls.isNotEmpty,
    );
    state = AsyncData(streamingState);

    if (pageUrls.isEmpty) {
      state = AsyncData(streamingState.copyWith(isStreamingPage: false));
      return;
    }

    final repository = ref.read(galleryRepositoryProvider);
    _pageStreamSub = repository
        .streamPageItems(pageUrls: pageUrls, cancelToken: token)
        .listen(
          (event) {
            if (_isDisposed || gen != _loadGeneration || !state.hasValue) {
              return;
            }
            final current = state.value!;
            final slots = List<GallerySlot>.from(current.pageSlots);

            if (event.isHydration) {
              for (final entry in event.hydratedSlots!.entries) {
                if (entry.key >= 0 && entry.key < slots.length) {
                  slots[entry.key] = GallerySlot.loaded(
                    slots[entry.key].url,
                    entry.value,
                  );
                }
              }
              state = AsyncData(current.copyWith(pageSlots: slots));
            } else if (event.isSlotSuccess && event.index != null) {
              final idx = event.index!;
              if (idx >= 0 && idx < slots.length) {
                slots[idx] = GallerySlot.loaded(event.url!, event.item!);
                state = AsyncData(current.copyWith(pageSlots: slots));
              }
            } else if (event.isSlotError && event.index != null) {
              final idx = event.index!;
              if (idx >= 0 && idx < slots.length) {
                slots[idx] = GallerySlot.failed(
                  event.url!,
                  errorMessage: "Couldn't load gallery",
                );
                state = AsyncData(current.copyWith(pageSlots: slots));
              }
            }
          },
          onError: (_) {
            if (_isDisposed || gen != _loadGeneration || !state.hasValue) {
              return;
            }
            state = AsyncData(state.value!.copyWith(isStreamingPage: false));
          },
          onDone: () {
            if (_isDisposed || gen != _loadGeneration || !state.hasValue) {
              return;
            }
            state = AsyncData(state.value!.copyWith(isStreamingPage: false));
          },
        );
  }

  /// Diff-only pull-to-refresh: preserves cached cards and scrapes only new/missing URLs.
  Future<void> refreshProfile() async {
    if (_isDisposed) return;
    if (!state.hasValue) {
      await retry();
      return;
    }

    final current = state.value!;
    state = AsyncData(current.copyWith(isRefreshing: true));

    _profileCancelToken?.cancel('Refresh superseded');
    final token = _profileCancelToken = CancelToken();
    final repository = ref.read(galleryRepositoryProvider);

    try {
      final listing = await repository.fetchProfileListings(
        arg.profileUrl,
        cancelToken: token,
        forceRefresh: true,
      );
      if (_isDisposed || token.isCancelled || !state.hasValue) return;

      final freshUrls = listing.urls;
      final urlToCodeMap = _precomputeUrlCodes(freshUrls);
      final latest = state.value!;
      final nextState = latest.copyWith(
        allGalleryUrls: freshUrls,
        filteredUrls: List<String>.from(freshUrls),
        urlToCodeMap: urlToCodeMap,
        currentPage: 1,
        isRefreshing: false,
      );
      _startPageStream(nextState, targetPage: 1, preserveLoaded: true);
    } catch (_) {
      if (_isDisposed || !state.hasValue) return;
      state = AsyncData(state.value!.copyWith(isRefreshing: false));
    }
  }

  /// Retries loading a single failed slot without disturbing sibling cards.
  Future<void> retrySlot(int index) async {
    if (_isDisposed || !state.hasValue) return;
    final current = state.value!;
    if (index < 0 || index >= current.pageSlots.length) return;

    final targetUrl = current.pageSlots[index].url;
    final gen = _loadGeneration;
    final slots = List<GallerySlot>.from(current.pageSlots);
    slots[index] = GallerySlot.loading(targetUrl);
    state = AsyncData(current.copyWith(pageSlots: slots));

    final token = _pageCancelToken ?? CancelToken();
    final repository = ref.read(galleryRepositoryProvider);

    await for (final event in repository.streamPageItems(
      pageUrls: [targetUrl],
      cancelToken: token,
    )) {
      if (_isDisposed || gen != _loadGeneration || !state.hasValue) return;
      final latest = state.value!;
      final updatedSlots = List<GallerySlot>.from(latest.pageSlots);
      if (index >= updatedSlots.length) return;

      if (event.isHydration && event.hydratedSlots!.containsKey(0)) {
        updatedSlots[index] = GallerySlot.loaded(
          targetUrl,
          event.hydratedSlots![0]!,
        );
        state = AsyncData(latest.copyWith(pageSlots: updatedSlots));
      } else if (event.isSlotSuccess) {
        updatedSlots[index] = GallerySlot.loaded(targetUrl, event.item!);
        state = AsyncData(latest.copyWith(pageSlots: updatedSlots));
      } else if (event.isSlotError) {
        updatedSlots[index] = GallerySlot.failed(
          targetUrl,
          errorMessage: "Couldn't load gallery",
        );
        state = AsyncData(latest.copyWith(pageSlots: updatedSlots));
      }
    }
  }

  Future<void> retry() async {
    _cancelAllLoads();
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final cacheService = ref.read(galleryCacheServiceProvider);
      final isCelebrityFavorite = await cacheService.isCelebrityInFavorites(
        arg.celebrityName,
        arg.profileUrl,
      );
      final favoriteUrls = await cacheService.getFavoriteGalleryUrls(
        arg.celebrityName,
      );

      final emptyState = GalleryLinksState(
        allGalleryUrls: const [],
        filteredUrls: const [],
        pageSlots: const [],
        favoriteUrls: favoriteUrls,
        urlToCodeMap: const {},
        currentPage: 1,
        isCelebrityFavorite: isCelebrityFavorite,
        isNavigating: false,
      );

      return _fetchInitialProfile(emptyState);
    });
  }

  void filterGalleries(String query) {
    if (_isDisposed || !state.hasValue) return;

    final current = state.value!;
    final List<String> filteredUrls;
    if (query.isEmpty) {
      filteredUrls = List<String>.from(current.allGalleryUrls);
    } else {
      filteredUrls = current.allGalleryUrls.where((url) {
        final code = current.urlToCodeMap[url];
        return code != null && code.startsWith(query);
      }).toList();
    }

    final updated = current.copyWith(
      filteredUrls: filteredUrls,
      currentPage: 1,
    );
    _startPageStream(updated, targetPage: 1, preserveLoaded: true);
  }

  void changePage(int page) {
    goToPage(page);
  }

  void goToPage(int page) {
    if (_isDisposed || !state.hasValue) return;
    final current = state.value!;
    if (page < 1 || (current.totalPages > 0 && page > current.totalPages)) {
      return;
    }
    _startPageStream(current, targetPage: page);
  }

  Future<void> toggleCelebrityFavorite() async {
    if (_isDisposed || !state.hasValue) return;

    final cacheService = ref.read(galleryCacheServiceProvider);
    final isFav = await cacheService.toggleCelebrityFavorite(
      arg.celebrityName,
      arg.profileUrl,
      arg.thumbnailUrl,
    );

    if (_isDisposed || !state.hasValue) return;
    state = AsyncData(state.value!.copyWith(isCelebrityFavorite: isFav));
  }

  Future<void> toggleGalleryFavorite(GalleryItem item) async {
    if (_isDisposed || !state.hasValue) return;

    final cacheService = ref.read(galleryCacheServiceProvider);
    await cacheService.toggleGalleryFavorite(item, arg.celebrityName);

    if (_isDisposed || !state.hasValue) return;
    final favoriteUrls = Set<String>.from(state.value!.favoriteUrls);
    if (favoriteUrls.contains(item.url)) {
      favoriteUrls.remove(item.url);
    } else {
      favoriteUrls.add(item.url);
    }

    state = AsyncData(state.value!.copyWith(favoriteUrls: favoriteUrls));
  }

  Future<bool> checkGalleryAvailability(String galleryUrl) async {
    if (_isDisposed || !state.hasValue || state.value!.isNavigating) {
      return false;
    }

    state = AsyncData(state.value!.copyWith(isNavigating: true));

    try {
      final repository = ref.read(galleryRepositoryProvider);
      return await repository.checkGalleryAvailability(galleryUrl);
    } finally {
      if (!_isDisposed && state.hasValue) {
        state = AsyncData(state.value!.copyWith(isNavigating: false));
      }
    }
  }
}
