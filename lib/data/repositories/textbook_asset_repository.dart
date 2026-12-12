import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/subjects.dart';
import '../../domain/entities/textbook_catalog.dart';

/// Loads bundled textbook catalogs (`assets/books/books-*.json`, 250 lessons)
/// and overlays any cloud hot-updated catalogs stored under `hot_assets/books/`.
class TextbookAssetRepository {
  TextbookAssetRepository({
    this.hotAssetsDirProvider,
    AssetBundle? bundle,
  }) : _bundle = bundle ?? rootBundle;

  final Future<String?> Function()? hotAssetsDirProvider;
  final AssetBundle _bundle;
  final Map<String, TextbookCatalog> _cache = <String, TextbookCatalog>{};

  Future<TextbookCatalog?> loadForSubject(String subjectId) async {
    if (_cache.containsKey(subjectId)) return _cache[subjectId];
    final config = subjectById(subjectId);
    if (config == null || !config.hasCatalogAsset) return null;

    // 1. Check cloud hot-updated override first (enables textbook updates without binary reinstall)
    if (hotAssetsDirProvider != null) {
      try {
        final hotDir = await hotAssetsDirProvider!();
        if (hotDir != null) {
          final hotFile = File(p.join(hotDir, 'books', 'books-$subjectId.json'));
          if (await hotFile.exists()) {
            final raw = await hotFile.readAsString();
            final catalog = TextbookCatalog.fromJson(
              jsonDecode(raw) as Map<String, dynamic>,
            );
            _cache[subjectId] = catalog;
            return catalog;
          }
        }
      } catch (_) {
        // Fall through to bundled asset
      }
    }

    // 2. Load bundled Flutter asset
    try {
      final raw = await _bundle.loadString('assets/books/books-$subjectId.json');
      final catalog = TextbookCatalog.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      _cache[subjectId] = catalog;
      return catalog;
    } catch (_) {
      return null;
    }
  }

  void clearCache() => _cache.clear();
}
