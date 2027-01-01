import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../../shared/services/favorites_service.dart';
import '../models/latest_item.dart';
import '../services/latest_scraper_service.dart';
import '../services/profile_fetch_service.dart';

class LatestController extends ChangeNotifier {
  final LatestScraperService _scraperService;

  LatestController({LatestScraperService? scraperService})
    : _scraperService = scraperService ?? LatestScraperService();

  List<LatestItem> items = [];
  bool isLoading = true;
  bool isRefreshing = false;
  String? errorMessage;
  Map<int, bool> loadingProfileLinks = {};
  Set<String> favoriteUrls = {};

  CancelToken? _cancelToken;
  int _generation = 0;
  bool _isDisposed = false;

  Future<void> initialize(String endpointUrl) async {
    final cached = LatestScraperService.getCached(endpointUrl);
    if (cached != null && cached.isNotEmpty) {
      items = cached;
      isLoading = false;
      errorMessage = null;
      _safeNotify();
    }

    unawaited(loadFavorites());
    await fetchItems(endpointUrl);
  }

  Future<void> loadFavorites() async {
    final loaded = await CommonFavoritesService.loadLatestFavorites();
    if (_isDisposed) return;
    favoriteUrls = loaded;
    _safeNotify();
  }

  Future<void> toggleFavorite(BuildContext context, int index) async {
    if (index < 0 || index >= items.length) return;
    final item = items[index];
    final fallbackName = (item.name != null && item.name!.isNotEmpty)
        ? item.name!
        : item.title;

    final added = await CommonFavoritesService.toggleLatestFavorite(
      item,
      favoriteUrls,
    );
    _safeNotify();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added
                ? 'Added $fallbackName to favorites'
                : 'Removed $fallbackName from favorites',
          ),
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> refresh(String url) => fetchItems(url, forceRefresh: true);

  Future<void> fetchItems(String url, {bool forceRefresh = false}) async {
    final generation = ++_generation;
    _cancelToken?.cancel('Superseded by new Latest load');
    final token = CancelToken();
    _cancelToken = token;

    if (forceRefresh) {
      isRefreshing = true;
    } else if (items.isEmpty) {
      isLoading = true;
    }
    errorMessage = null;
    _safeNotify();

    try {
      final fetched = await _scraperService.fetchStarzoneLinks(
        url,
        cancelToken: token,
        forceRefresh: forceRefresh,
      );
      if (_isDisposed || generation != _generation || token.isCancelled) return;
      items = fetched;
      errorMessage = null;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e) || token.isCancelled || _isDisposed) return;
      if (generation != _generation) return;
      if (items.isEmpty) {
        errorMessage = e.message ?? 'Failed to load updates';
      }
    } catch (e) {
      if (_isDisposed || generation != _generation || token.isCancelled) return;
      debugPrint('Error: $e');
      if (items.isEmpty) {
        errorMessage = e.toString();
      }
    } finally {
      if (!_isDisposed && generation == _generation) {
        isLoading = false;
        isRefreshing = false;
        _safeNotify();
      }
    }
  }

  Future<void> fetchCelebrityName(BuildContext context, int index) async {
    if (index < 0 || index >= items.length) return;
    final item = items[index];
    await ProfileFetchService.fetchCelebrityName(context, item, (name, href) {
      if (_isDisposed || index >= items.length) return;
      items[index].name = name;
      items[index].profileLink = href;
      _safeNotify();
    });
  }

  Future<void> fetchAndNavigateToProfile(BuildContext context, int index) async {
    if (index < 0 || index >= items.length) return;
    final item = items[index];
    await ProfileFetchService.fetchAndNavigateToProfile(
      context,
      item,
      () {
        if (_isDisposed) return;
        loadingProfileLinks[index] = true;
        _safeNotify();
      },
      (name, href) {
        if (_isDisposed) return;
        if (index < items.length) {
          if (name != null) items[index].name = name;
          if (href != null) items[index].profileLink = href;
        }
        loadingProfileLinks[index] = false;
        _safeNotify();
      },
    );
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _generation++;
    _cancelToken?.cancel('LatestController disposed');
    super.dispose();
  }
}
