import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/models/media_details.dart';
import 'package:exalere/models/media_item.dart';
import 'package:exalere/models/stream_source.dart';
import 'package:exalere/providers/app_provider.dart';
import 'package:exalere/services/provider_registry.dart';
import 'package:exalere/services/stream_availability_service.dart';

class _SlowProvider extends MediaProviderPlugin {
  _SlowProvider({
    this.id = 'slow.provider',
    this.searchable = false,
    this.searchDelay = Duration.zero,
    this.searchResult = const [],
    this.throwOnSearch = false,
    this.streamDelay = Duration.zero,
    this.streamResult = const [],
    this.catalogItems = const [],
  });

  @override
  final String id;
  final bool searchable;
  final Duration searchDelay;
  final List<MediaItem> searchResult;
  final bool throwOnSearch;
  final Duration streamDelay;
  final List<StreamSource> streamResult;
  final List<MediaItem> catalogItems;

  int searchCalls = 0;
  int streamCalls = 0;

  @override
  String get name => 'Slow $id';

  @override
  bool get supportsSearch => searchable;

  @override
  bool get supportsCatalogFeeds => true;

  @override
  bool get supportsStreams => true;

  @override
  bool get supportsMovies => true;

  @override
  bool get supportsSeries => true;

  @override
  Future<void> init() async {}

  @override
  Future<List<MediaItem>> getCatalogFeed({
    String? category,
    int page = 1,
  }) async => catalogItems;

  @override
  Future<List<MediaItem>> search(String query) async {
    searchCalls++;
    if (searchDelay > Duration.zero) {
      await Future<void>.delayed(searchDelay);
    }
    if (throwOnSearch) throw Exception('network unavailable');
    return searchResult;
  }

  @override
  Future<MediaDetails?> getDetails(String id) async => null;

  @override
  Future<List<StreamSource>> getStreams({
    required String subjectId,
    String? title,
    String? year,
    String? imdbId,
    int? season,
    int? episode,
    String? originProviderId,
    bool? isSeries,
  }) async {
    streamCalls++;
    if (streamDelay > Duration.zero) {
      await Future<void>.delayed(streamDelay);
    }
    return streamResult;
  }
}

MediaItem _metadataItem(String title) => MediaItem(
  id: 'tmdb_$title',
  title: title,
  mediaType: MediaType.movie,
  year: '2024',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ProviderRegistry().clearAll();
    await StreamAvailabilityService().reset();
  });

  tearDown(() {
    ProviderRegistry().clearAll();
  });

  group('availability probing waits instead of declaring unavailable', () {
    test(
      'a failed/timed-out probe is kept and is not cached negative',
      () async {
        final provider = _SlowProvider(searchable: true, throwOnSearch: true);
        ProviderRegistry().registerProvider(provider);
        final service = StreamAvailabilityService();
        final item = _metadataItem('Dune');

        // Unknown is optimistic: the title stays visible.
        expect(await service.isAvailable(item), isTrue);
        expect(service.cachedEntryCount, 0);
        expect(provider.searchCalls, 1);

        // Not cached: asking again retries the provider.
        expect(await service.isAvailable(item), isTrue);
        expect(provider.searchCalls, 2);
      },
    );

    test('a slow search is not cut off by the old 8-second verdict', () async {
      // The provider answers after a short delay in this test; the important
      // part is that a late positive verdict wins and is cached.
      final provider = _SlowProvider(
        searchable: true,
        searchDelay: const Duration(milliseconds: 150),
        searchResult: [_metadataItem('Dune')],
        streamDelay: const Duration(milliseconds: 100),
        streamResult: const [
          StreamSource(
            quality: '1080p',
            resolution: '1920x1080',
            format: 'MP4',
            url: 'https://cdn.example/dune.mp4',
          ),
        ],
      );
      ProviderRegistry().registerProvider(provider);
      final service = StreamAvailabilityService();
      final item = _metadataItem('Dune');

      expect(await service.isAvailable(item), isTrue);
      expect(service.cachedEntryCount, 1);
      expect(provider.streamCalls, 1);
    });

    test(
      'filterAvailable returns within its budget and keeps unresolved titles',
      () async {
        final provider = _SlowProvider(
          searchable: true,
          searchDelay: const Duration(milliseconds: 600),
          searchResult: [_metadataItem('Dune')],
        );
        ProviderRegistry().registerProvider(provider);

        final watch = Stopwatch()..start();
        final kept = await StreamAvailabilityService().filterAvailable([
          _metadataItem('Dune'),
          _metadataItem('Arrival'),
        ], budget: const Duration(milliseconds: 60));
        watch.stop();

        expect(kept.map((i) => i.title), containsAll(['Dune', 'Arrival']));
        expect(watch.elapsed, lessThan(const Duration(milliseconds: 450)));

        // Let the abandoned probes finish before the next test resets state.
        await Future<void>.delayed(const Duration(milliseconds: 750));
      },
    );

    test('confirmed dead titles inside the budget are still dropped', () async {
      final provider = _SlowProvider(searchable: true, searchResult: const []);
      ProviderRegistry().registerProvider(provider);

      final kept = await StreamAvailabilityService().filterAvailable([
        _metadataItem('Nonexistent'),
      ], budget: const Duration(seconds: 1));
      expect(kept, isEmpty);
    });
  });

  group('Home paints before the availability pass', () {
    test('loadHomeFeeds returns before slow stream probes finish', () async {
      final catalogItems = [
        MediaItem(
          id: 'tmdb_1',
          title: 'Dune',
          mediaType: MediaType.movie,
          year: '2021',
          backdropUrl: 'https://image.example/dune.jpg',
          posterUrl: 'https://image.example/dune-poster.jpg',
        ),
      ];
      final provider = _SlowProvider(
        id: 'slow.home',
        catalogItems: catalogItems,
        streamDelay: const Duration(milliseconds: 400),
        streamResult: const [
          StreamSource(
            quality: '1080p',
            resolution: '1920x1080',
            format: 'MP4',
            url: 'https://cdn.example/dune.mp4',
          ),
        ],
      );
      ProviderRegistry().registerProvider(provider);

      final app = AppProvider();
      final watch = Stopwatch()..start();
      await app.loadHomeFeeds();
      watch.stop();

      expect(watch.elapsed, lessThan(const Duration(milliseconds: 300)));
      expect(app.isLoadingHome, isFalse);
      expect(app.featuredFeed.map((i) => i.title), contains('Dune'));

      // The background pass is allowed to settle; Home stays populated.
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(app.featuredFeed.map((i) => i.title), contains('Dune'));
    });

    test('theme data is cached until an appearance setting changes', () async {
      final app = AppProvider();
      final firstDark = app.darkThemeData;
      final firstLight = app.lightThemeData;
      expect(identical(firstDark, app.darkThemeData), isTrue);
      expect(identical(firstLight, app.lightThemeData), isTrue);

      await app.setAccentColorIndex(1);
      expect(identical(firstDark, app.darkThemeData), isFalse);
      expect(identical(app.darkThemeData, app.darkThemeData), isTrue);
    });
  });
}
