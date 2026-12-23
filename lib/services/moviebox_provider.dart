import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/media_item.dart';
import '../models/media_details.dart';
import '../models/stream_source.dart';
import '../plugins/moviebox/moviebox_parser.dart';
import 'moviebox_client.dart';
import 'moviebox_config_service.dart';
import 'moviebox_endpoints.dart';

class MovieBoxProvider {
  final MovieBoxClient _client;

  MovieBoxProvider({MovieBoxClient? client})
    : _client = client ?? MovieBoxClient();

  Future<void> init() async {
    await _client.init();
  }

  /// Detect MovieBox 23-second deprecation/upgrade placeholder videos.
  ///
  /// Mirrors upstream `is_deprecation_notice_url` in MovieBox-TUI
  /// `src/providers/moviebox/adapt.rs`.
  static bool isDeprecationNoticeUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();
    return lower.contains('1c7de0bd3393702d9191801f15f88f8d') ||
        lower.contains('9a0461bc39da389663bf3dbb17091d3f') ||
        lower.contains('b164fbfb4347792950bdfbfb563d39d9') ||
        lower.contains('/notice.mp4') ||
        lower.contains('notice_video') ||
        lower.contains('deprecat') ||
        (lower.contains('macdn.aoneroom.com') && lower.contains('/other/'));
  }

  /// Format resolution list and compute top resolution label and available quality tiers
  static (
    String topRes,
    String formattedResList,
    List<String> availableQualities,
  )
  parseResolutions(String? rawResolutions) {
    if (rawResolutions == null || rawResolutions.trim().isEmpty) {
      return ('1080p', '1080p • 720p • 480p', ['1080p', '720p', '480p']);
    }
    final nums = <int>{};
    for (final part in rawResolutions.split(RegExp(r'[,|/]'))) {
      final match = RegExp(r'\d{3,4}').firstMatch(part);
      if (match != null) {
        final val = int.tryParse(match.group(0)!);
        if (val != null) nums.add(val);
      }
    }
    if (nums.isEmpty) {
      return ('1080p', '1080p', ['1080p']);
    }
    final sorted = nums.toList()..sort((a, b) => b.compareTo(a));
    final qualities = sorted.map((n) => '${n}p').toList();
    final top = qualities.first;
    final formatted = qualities.join(' • ');
    return (top, formatted, qualities);
  }

  /// Sanitize cookie string to retain only name=value pairs, stripping HTTP response attributes
  /// (Path, Domain, Expires, Max-Age, Secure, HttpOnly, SameSite) which are invalid in client request Cookie headers.
  static String sanitizeCookieString(String rawCookie) {
    if (rawCookie.isEmpty) return '';
    final ignoredAttributes = {
      'path',
      'domain',
      'expires',
      'max-age',
      'secure',
      'httponly',
      'samesite',
    };
    final pairs = <String>[];
    for (final part in rawCookie.split(';')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      final eqIdx = trimmed.indexOf('=');
      if (eqIdx <= 0) continue;
      final key = trimmed.substring(0, eqIdx).trim().toLowerCase();
      if (ignoredAttributes.contains(key)) continue;
      pairs.add(trimmed);
    }
    return pairs.join('; ');
  }

  static List<int>? _decodeB64Padded(String input) {
    final padding = (4 - input.length % 4) % 4;
    final normalized = padding > 0 ? '$input${'=' * padding}' : input;
    try {
      return base64Decode(normalized);
    } catch (_) {
      return null;
    }
  }

  /// Upstream `to_dash_mpd`: only returns a hosted `.mpd` URL. Rejects HLS
  /// paths, unhosted paths and non-manifest URLs carrying an extension.
  static String? _toDashMpd(String urlStr) {
    var base = urlStr.trim();
    while (base.endsWith('*')) {
      base = base.substring(0, base.length - 1);
    }
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.isEmpty ||
        !(base.startsWith('http://') || base.startsWith('https://'))) {
      return null;
    }
    if (base.split('/').any((seg) => seg == 'hls')) return null;

    final afterScheme = base.startsWith('https://')
        ? base.substring('https://'.length)
        : base.substring('http://'.length);
    final slashIdx = afterScheme.indexOf('/');
    if (slashIdx < 0) return null;
    final hostPart = afterScheme.substring(0, slashIdx);
    final pathPart = afterScheme.substring(slashIdx + 1);
    if (!hostPart.contains('.') || pathPart.isEmpty) return null;

    if (base.endsWith('.mpd')) return base;
    final lastSegment = base.split('/').last;
    if (lastSegment.contains('.')) return null;
    return '$base/index.mpd';
  }

  static int _statementRenditionHeight(String resource) {
    var best = 0;
    for (final match in RegExp(r'(\d+)').allMatches('$resource/')) {
      final value = int.tryParse(match.group(1)!);
      if (value != null &&
          const {2160, 1440, 1080, 720, 480, 360, 240}.contains(value) &&
          value > best) {
        best = value;
      }
    }
    return best;
  }

  /// Resolve DASH manifest index.mpd from CloudFront-Policy or Edge-Cache-Cookie (urlprefix)
  static String? resolveDashManifestFromPolicy(String signCookie) {
    if (signCookie.isEmpty) return null;

    for (final part in signCookie.split(';')) {
      final trimmed = part.trim();

      // 1. Edge-Cache-Cookie urlprefix check (MovieBox v2 play-info updated format)
      final urlPrefixIdx = trimmed.indexOf('urlprefix=');
      if (urlPrefixIdx != -1) {
        final prefixPart = trimmed.substring(
          urlPrefixIdx + 'urlprefix='.length,
        );
        final b64Token = prefixPart.split(':').first.trim();
        final normalized = b64Token.replaceAll('-', '+').replaceAll('_', '/');
        final decodedBytes = _decodeB64Padded(normalized);
        if (decodedBytes != null) {
          try {
            final urlStr = utf8.decode(decodedBytes);
            final mpd = _toDashMpd(urlStr);
            if (mpd != null) return mpd;
          } catch (_) {}
        }
      }

      // 2. CloudFront-Policy legacy format check
      if (trimmed.startsWith('CloudFront-Policy=')) {
        final rawPolicy = trimmed.substring('CloudFront-Policy='.length).trim();
        final normalized = rawPolicy
            .replaceAll('-', '+')
            .replaceAll('_', '=')
            .replaceAll('~', '/');
        final decodedBytes = _decodeB64Padded(normalized);
        if (decodedBytes == null) continue;
        try {
          final decodedJson = jsonDecode(utf8.decode(decodedBytes));
          if (decodedJson is Map && decodedJson['Statement'] is List) {
            var bestHeight = -1;
            String? bestMpd;
            for (final statement in decodedJson['Statement'] as List) {
              if (statement is! Map || statement['Resource'] is! String) {
                continue;
              }
              final resource = statement['Resource'] as String;
              final mpd = _toDashMpd(resource);
              if (mpd == null) continue;
              final height = _statementRenditionHeight(resource);
              if (height > bestHeight) {
                bestHeight = height;
                bestMpd = mpd;
              }
            }
            if (bestMpd != null) return bestMpd;
          }
        } catch (_) {}
      }
    }
    return null;
  }

  static String _urlBase(String url) => url.split('?').first;

  static bool _isSafeHttpUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final lower = url.toLowerCase();
    if (!(lower.startsWith('http://') || lower.startsWith('https://'))) {
      return false;
    }
    if (isDeprecationNoticeUrl(url)) return false;
    final uri = Uri.tryParse(url);
    return uri != null && uri.host.isNotEmpty;
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  static String? _firstString(Map<dynamic, dynamic> item, List<String> keys) {
    for (final key in keys) {
      final value = item[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  static String? _firstHttpUrl(Map<dynamic, dynamic> item) {
    final link = _firstString(item, const [
      'resourceLink',
      'url',
      'downloadUrl',
      'playUrl',
      'downUrl',
      'link',
      'fileUrl',
    ]);
    return _isSafeHttpUrl(link) ? link : null;
  }

  /// Reads the signed CDN files from a subject details payload.
  ///
  /// MovieBox serves a placeholder clip from play-info/resource listings while
  /// subject details still expose real files under `resourceDetectors`:
  /// detectors either carry `resolutionList` entries or a single `downloadUrl`
  /// with its resolution encoded in `resourceLink` (e.g. `Inception-480P-h265`).
  static List<StreamSource> parseDetectorSources(
    Map<dynamic, dynamic> details, {
    required String userAgent,
    int season = 0,
    int episode = 0,
    String providerId = 'moviebox',
    String providerName = 'MovieBox',
  }) {
    Map<dynamic, dynamic>? container;
    final data = details['data'];
    final subject = details['subject'];
    final candidates = <dynamic>[
      if (data is Map) data,
      details,
      if (subject is Map) subject,
      if (data is Map && data['subject'] is Map) data['subject'],
      if (details['data'] is Map && details['data']['subject'] is Map)
        details['data']['subject'],
    ];
    for (final candidate in candidates) {
      if (candidate is Map && candidate['resourceDetectors'] is List) {
        container = candidate;
        break;
      }
    }
    if (container == null) return const [];

    final detectors = container['resourceDetectors'] as List;
    final title =
        container['title']?.toString() ?? details['title']?.toString() ?? '';

    final items = <Map<dynamic, dynamic>>[];
    for (final detector in detectors) {
      if (detector is! Map) continue;
      final resolutionList = detector['resolutionList'];
      if (resolutionList is List && resolutionList.isNotEmpty) {
        for (final entry in resolutionList) {
          if (entry is Map) items.add(entry);
        }
        continue;
      }
      final downloadUrl = detector['downloadUrl']?.toString() ?? '';
      if (downloadUrl.isEmpty) continue;
      final sourceLink = detector['resourceLink']?.toString() ?? '';
      final inferredResolution = _resolutionFromSourceLink(sourceLink);
      items.add({
        'title': title,
        'resourceLink': downloadUrl,
        'se': detector['se'] ?? season,
        'ep': detector['ep'] ?? episode,
        'size': ?detector['firstSize'],
        'codecName': ?detector['codecName'],
        'resourceId': ?detector['resourceId'],
        'uploadBy': ?detector['uploadBy'],
        'resolution': ?inferredResolution,
      });
    }

    final sources = <StreamSource>[];
    final seen = <String>{};
    for (final item in items) {
      final se = _parseInt(item['se']) ?? 0;
      final ep = _parseInt(item['ep']) ?? 0;
      if (se != season || ep != episode) continue;
      final link = _firstHttpUrl(item);
      if (link == null) continue;
      if (!seen.add(_urlBase(link))) continue;

      final (topRes, resDisplay, qualityList) = parseResolutions(
        item['resolution']?.toString(),
      );
      sources.add(
        StreamSource(
          quality: '$topRes Direct',
          resolution: resDisplay,
          format: 'MP4',
          url: link,
          // Direct CDN files reject the DASH Referer with HTTP 429.
          headers: {'User-Agent': userAgent},
          codec: item['codecName']?.toString() ?? item['codec']?.toString(),
          sizeBytes: _parseInt(item['size']) ?? _parseInt(item['firstSize']),
          resourceId: item['resourceId']?.toString() ?? item['id']?.toString(),
          server: 'MovieBox Direct',
          providerId: providerId,
          providerName: providerName,
          availableQualities: qualityList,
        ),
      );
    }
    return sources;
  }

  static int? _resolutionFromSourceLink(String link) {
    final upper = link.toUpperCase();
    final match = RegExp(r'(?<!\d)(\d{3,4})P').firstMatch(upper);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// Parses play-info/v2 streams into direct MP4 and DASH fallback sources.
  static List<StreamSource> parsePlayInfoSources(
    Map<dynamic, dynamic> payload, {
    required String userAgent,
    String referer = MovieBoxConfigService.defaultStreamReferer,
    String providerId = 'moviebox',
    String providerName = 'MovieBox',
  }) {
    final data = payload['data'] is Map ? payload['data'] : payload;
    final streams = data['streams'];
    if (streams is! List) return const [];
    final rootDisplayResolutions = data['displayResolutions']?.toString();

    final sources = <StreamSource>[];
    for (var i = 0; i < streams.length; i++) {
      final stream = streams[i];
      if (stream is! Map) continue;

      // A source reporting under ~45 s is an advert/placeholder, not a release.
      final durationSeconds = _parseInt(stream['duration']);
      if (durationSeconds != null && durationSeconds <= 45) continue;

      final streamId =
          _parseInt(stream['id'])?.toString() ?? stream['id']?.toString();
      final format = stream['format']?.toString() ?? 'MP4';
      final codec = stream['codecName'] ?? stream['codec'];
      final signCookie = stream['signCookie']?.toString() ?? '';
      final streamUrl = stream['url']?.toString() ?? '';
      final rawResolutions =
          stream['resolutions']?.toString() ??
          rootDisplayResolutions ??
          '1080,720,480';
      final (topRes, resDisplay, qualityList) = parseResolutions(
        rawResolutions,
      );
      final sizeBytes = _parseInt(stream['size']);

      final headers = <String, String>{
        'User-Agent': userAgent,
        if (referer.isNotEmpty) 'Referer': referer,
      };
      final cleanCookie = sanitizeCookieString(signCookie);
      if (cleanCookie.isNotEmpty) headers['Cookie'] = cleanCookie;

      final dashUrl = resolveDashManifestFromPolicy(signCookie);
      final directUrl =
          (streamUrl.startsWith('http') && !isDeprecationNoticeUrl(streamUrl))
          ? streamUrl
          : null;

      final labelPrefix = streams.length > 1 ? 'MovieBox ${i + 1}' : 'MovieBox';

      if (directUrl != null && directUrl != dashUrl) {
        sources.add(
          StreamSource(
            quality: '$topRes Direct',
            resolution: resDisplay,
            format: format,
            url: directUrl,
            headers: headers,
            codec: codec?.toString(),
            sizeBytes: sizeBytes,
            resourceId: streamId,
            server: labelPrefix,
            providerId: providerId,
            providerName: providerName,
            availableQualities: qualityList,
          ),
        );
      }

      if (dashUrl != null) {
        final dashQualityLabel = qualityList.length > 1
            ? 'Auto (Up to $topRes)'
            : topRes;
        sources.add(
          StreamSource(
            quality: dashQualityLabel,
            resolution: resDisplay,
            format: 'DASH',
            url: dashUrl,
            headers: headers,
            codec: codec?.toString(),
            sizeBytes: sizeBytes,
            resourceId: streamId,
            server: directUrl != null ? '$labelPrefix (DASH)' : labelPrefix,
            providerId: providerId,
            providerName: providerName,
            availableQualities: qualityList,
          ),
        );
      }
    }
    return sources;
  }

  static List<dynamic> _extractResourceList(dynamic payload) {
    if (payload is Map) {
      for (final key in const ['list', 'items', 'resources']) {
        final value = payload[key];
        if (value is List) return value;
      }
      if (payload['data'] != null) return _extractResourceList(payload['data']);
    } else if (payload is List) {
      return payload;
    }
    return const [];
  }

  /// Finds the matching recovered resource entry in a resource-position/v2
  /// response payload (matching resource id, season/episode and a playable URL).
  static Map<dynamic, dynamic>? findResourceRecoveryCandidate(
    dynamic payload, {
    required String resourceId,
    int? season,
    int? episode,
  }) {
    for (final item in _extractResourceList(payload)) {
      if (item is! Map) continue;
      final candidateId =
          item['resourceId']?.toString() ?? item['id']?.toString();
      if (candidateId != resourceId) continue;
      if (_parseInt(item['se']) != season || _parseInt(item['ep']) != episode) {
        continue;
      }
      if (_firstHttpUrl(item) == null) continue;
      return item;
    }
    return null;
  }

  static StreamSource _resourceStreamSource({
    required String url,
    required dynamic rawResolution,
    required String? codec,
    required int? sizeBytes,
    required String? resourceId,
    required String userAgent,
    String qualityPrefix = '',
    String providerId = 'moviebox',
    String providerName = 'MovieBox',
  }) {
    final (topRes, resDisplay, qualityList) = parseResolutions(
      rawResolution?.toString(),
    );
    return StreamSource(
      quality: '$topRes$qualityPrefix Direct',
      resolution: resDisplay,
      format: 'MP4',
      url: url,
      headers: {'User-Agent': userAgent},
      codec: codec,
      sizeBytes: sizeBytes,
      resourceId: resourceId,
      server: 'MovieBox Direct',
      providerId: providerId,
      providerName: providerName,
      availableQualities: qualityList,
    );
  }

  static int _resolutionRank(StreamSource source) {
    for (final raw in [source.quality, source.resolution]) {
      final match = RegExp(r'(\d{3,4})').firstMatch(raw);
      if (match != null) {
        final value = int.tryParse(match.group(1)!);
        if (value != null) return value;
      }
    }
    return 0;
  }

  static List<StreamSource> dedupeAndSortSources(List<StreamSource> sources) {
    final unique = <StreamSource>[];
    final indexByBase = <String, int>{};
    for (final source in sources) {
      if (!_isSafeHttpUrl(source.url)) continue;
      final base = _urlBase(source.url);
      final existingIndex = indexByBase[base];
      if (existingIndex != null) {
        final existing = unique[existingIndex];
        final existingHasCookie = existing.headers.containsKey('Cookie');
        final incomingHasCookie = source.headers.containsKey('Cookie');
        if (!existingHasCookie && incomingHasCookie) {
          unique[existingIndex] = source;
        }
        continue;
      }
      indexByBase[base] = unique.length;
      unique.add(source);
    }
    unique.sort((a, b) {
      final rankDiff = _resolutionRank(b).compareTo(_resolutionRank(a));
      if (rankDiff != 0) return rankDiff;
      return (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0);
    });
    return unique;
  }

  /// Get Homepage feed items by tab
  /// tabId: "0" = Featured / All, "1" = Movies, "2" = Series
  Future<List<MediaItem>> getHomepageFeed({
    String tabId = '0',
    int page = 1,
  }) async {
    try {
      final res = await _client.get(
        MovieBoxEndpoints.homepagePath(page: page, tabId: tabId),
      );

      if (res == null) return [];

      final List<dynamic> items = (res is Map ? res['items'] : res) ?? [];
      final List<MediaItem> mediaItems = [];
      final Set<String> seenIds = {};

      for (final group in items) {
        if (group is! Map) continue;

        // 1. Banner subjects
        final banner = group['banner'];
        if (banner is Map && banner['banners'] is List) {
          for (final b in banner['banners']) {
            if (b is Map && b['subject'] is Map) {
              var item = MovieBoxParser.parseMediaItem(b['subject']);
              if (item.backdropUrl == null || item.backdropUrl!.isEmpty) {
                String? bannerImg;
                if (b['image'] is Map) {
                  bannerImg = b['image']['url'];
                } else if (b['horizontalCover'] is Map) {
                  bannerImg = b['horizontalCover']['url'];
                } else if (b['banner'] is Map) {
                  bannerImg = b['banner']['url'];
                }
                bannerImg ??=
                    b['imgUrl'] ??
                    b['image']?.toString() ??
                    b['bannerUrl'] ??
                    b['horizontalCover']?.toString();
                if (bannerImg != null && bannerImg.isNotEmpty) {
                  item = item.copyWith(backdropUrl: bannerImg);
                }
              }
              if (item.id.isNotEmpty && seenIds.add(item.id)) {
                mediaItems.add(item);
              }
            }
          }
        }

        // 2. CustomData subjects
        final custom = group['customData'];
        if (custom is Map && custom['items'] is List) {
          for (final c in custom['items']) {
            if (c is Map && c['subject'] is Map) {
              final item = MovieBoxParser.parseMediaItem(c['subject']);
              if (item.id.isNotEmpty && seenIds.add(item.id)) {
                mediaItems.add(item);
              }
            }
          }
        }

        // 3. Direct subjects list
        final subjects = group['subjects'];
        if (subjects is List) {
          for (final s in subjects) {
            if (s is Map) {
              final item = MovieBoxParser.parseMediaItem(s);
              if (item.id.isNotEmpty && seenIds.add(item.id)) {
                mediaItems.add(item);
              }
            }
          }
        }
      }

      return mediaItems;
    } catch (e) {
      debugPrint('Error loading MovieBox homepage feed: $e');
      return [];
    }
  }

  /// Search titles
  Future<List<MediaItem>> search(String query, {int page = 1}) async {
    if (query.trim().isEmpty) return [];

    try {
      final payload = {
        'keyword': query,
        'page': page,
        'perPage': 15,
        'subjectType': 0,
      };

      final res = await _client.post(MovieBoxEndpoints.search, payload);

      if (res == null) return [];

      final List<dynamic> subjects;
      if (res is Map &&
          res['results'] is List &&
          (res['results'] as List).isNotEmpty &&
          res['results'][0] is Map &&
          res['results'][0]['subjects'] is List) {
        subjects = res['results'][0]['subjects'] as List;
      } else if (res is Map && res['list'] is List) {
        subjects = res['list'] as List;
      } else {
        subjects = [];
      }

      return subjects
          .whereType<Map<String, dynamic>>()
          .where((s) => s['hasResource'] != false && s['hasResource'] != 0)
          .map((s) => MovieBoxParser.parseMediaItem(s))
          .where((item) => item.id.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('MovieBox search error: $e');
      return [];
    }
  }

  /// Get title details & seasons
  Future<MediaDetails?> getDetails(String subjectId) async {
    try {
      final detailsRes = await _client.get(
        MovieBoxEndpoints.subjectGetPath(subjectId),
      );

      if (detailsRes == null || detailsRes is! Map) return null;

      final details = MovieBoxParser.parseMediaDetails(detailsRes);

      if (details.isSeries) {
        try {
          final seasonRes = await _client.get(
            MovieBoxEndpoints.seasonInfoPath(subjectId),
          );
          if (seasonRes is Map && seasonRes['seasons'] is List) {
            final List<Season> seasons = [];
            for (final s in seasonRes['seasons']) {
              if (s is Map) seasons.add(MovieBoxParser.parseSeason(s));
            }
            return MediaDetails(
              id: details.id,
              title: details.title,
              mediaType: details.mediaType,
              year: details.year,
              description: details.description,
              tagline: details.tagline,
              imdbRating: details.imdbRating,
              director: details.director,
              stars: details.stars,
              posterUrl: details.posterUrl,
              backdropUrl: details.backdropUrl,
              duration: details.duration,
              genres: details.genres,
              seasons: seasons,
              dubs: details.dubs,
              provider: details.provider,
            );
          }
        } catch (_) {}
      }

      return details;
    } catch (e) {
      debugPrint('MovieBox getDetails error: $e');
      return null;
    }
  }

  Future<Map<dynamic, dynamic>?> _recoverResourcePosition({
    required String subjectId,
    required String resourceId,
    required String failedUrl,
  }) async {
    try {
      final res = await _client.get(
        MovieBoxEndpoints.resourcePositionPath(
          subjectId: subjectId,
          resourceId: resourceId,
          failedUrl: failedUrl,
        ),
      );
      if (res is Map) return res;
      if (res is List) return {'list': res};
    } catch (e) {
      debugPrint('MovieBox resource-position recovery error: $e');
    }
    return null;
  }

  /// Get streams for movie (season=0, episode=0) or episode (season>0, episode>0)
  ///
  /// Queries subject details (for `resourceDetectors` signed CDN files),
  /// play-info/v2 (direct/DASH manifests) and the resource listing
  /// (`resource/v2` exact episode for series), then recovers placeholder
  /// resource links through `resource-position/v2`.
  Future<List<StreamSource>> getStreams({
    required String subjectId,
    int season = 0,
    int episode = 0,
  }) async {
    final isEpisode = season > 0 || episode > 0;
    final rawSources = <StreamSource>[];

    try {
      final detailsPath = MovieBoxEndpoints.subjectGetPath(subjectId);
      final playInfoPath = MovieBoxEndpoints.playInfoPath(
        subjectId,
        season: season,
        episode: episode,
      );
      final resourcePath = isEpisode
          ? MovieBoxEndpoints.episodeResourcePath(subjectId, season, episode)
          : MovieBoxEndpoints.resourcePagePath(subjectId, page: 1, perPage: 20);

      final results = await Future.wait([
        _client.get(detailsPath).catchError((e) {
          debugPrint('MovieBox details-for-streams error: $e');
          return null;
        }),
        _client.get(playInfoPath).catchError((e) {
          debugPrint('MovieBox play-info error: $e');
          return null;
        }),
        _client.get(resourcePath).catchError((e) {
          debugPrint('MovieBox resource error: $e');
          return null;
        }),
      ]);

      final detailsRes = results[0];
      final playInfoRes = results[1];
      final resourceRes = results[2];
      final referer = MovieBoxConfigService().streamReferer;

      // 1. Subject details: signed CDN files under resourceDetectors.
      if (detailsRes is Map) {
        rawSources.addAll(
          parseDetectorSources(
            detailsRes,
            userAgent: _client.userAgent,
            season: season,
            episode: episode,
          ),
        );
      }

      // 2. play-info/v2: DASH manifests and direct files.
      if (playInfoRes is Map) {
        rawSources.addAll(
          parsePlayInfoSources(
            playInfoRes,
            userAgent: _client.userAgent,
            referer: referer,
          ),
        );
      }

      // 3. Resource listing: direct files, or recover placeholders through
      // resource-position/v2 using the resource id.
      final resourceItems = _extractResourceList(resourceRes);
      final pendingRecoveries = <Future<StreamSource?>>[];
      for (final item in resourceItems) {
        if (item is! Map) continue;
        final itemSeason = _parseInt(item['se']);
        final itemEpisode = _parseInt(item['ep']);
        if (isEpisode) {
          if ((itemSeason != null && itemSeason != season) ||
              (itemEpisode != null && itemEpisode != episode)) {
            continue;
          }
        }
        final resourceId =
            item['resourceId']?.toString() ?? item['id']?.toString();
        final rawLink = _firstString(item, const [
          'resourceLink',
          'url',
          'downloadUrl',
          'playUrl',
          'downUrl',
          'link',
          'fileUrl',
        ]);
        final directLink = _isSafeHttpUrl(rawLink) ? rawLink : null;

        if (directLink != null) {
          rawSources.add(
            _resourceStreamSource(
              url: directLink,
              rawResolution: item['resolution'],
              codec: item['codecName']?.toString() ?? item['codec']?.toString(),
              sizeBytes: _parseInt(item['size']),
              resourceId: resourceId,
              userAgent: _client.userAgent,
            ),
          );
          continue;
        }

        // Only a placeholder URL carries the original resource context needed
        // for resource-position/v2 recovery.
        if (resourceId != null &&
            rawLink != null &&
            isDeprecationNoticeUrl(rawLink)) {
          final recoverySeason = itemSeason ?? (season > 0 ? season : null);
          final recoveryEpisode = itemEpisode ?? (episode > 0 ? episode : null);
          pendingRecoveries.add(
            _recoverResourcePosition(
              subjectId: subjectId,
              resourceId: resourceId,
              failedUrl: rawLink,
            ).then((payload) {
              if (payload == null) return null;
              final candidate = findResourceRecoveryCandidate(
                payload,
                resourceId: resourceId,
                season: recoverySeason,
                episode: recoveryEpisode,
              );
              if (candidate == null) return null;
              final recoveredUrl = _firstHttpUrl(candidate)!;
              return _resourceStreamSource(
                url: recoveredUrl,
                rawResolution: candidate['resolution'] ?? item['resolution'],
                codec:
                    candidate['codecName']?.toString() ??
                    candidate['codec']?.toString() ??
                    item['codecName']?.toString() ??
                    item['codec']?.toString(),
                sizeBytes:
                    _parseInt(candidate['size']) ?? _parseInt(item['size']),
                resourceId: resourceId,
                userAgent: _client.userAgent,
              );
            }),
          );
        }
      }
      if (pendingRecoveries.isNotEmpty) {
        final recovered = await Future.wait(pendingRecoveries);
        for (final source in recovered) {
          if (source != null) rawSources.add(source);
        }
      }

      return dedupeAndSortSources(rawSources);
    } catch (e) {
      debugPrint('MovieBox getStreams error: $e');
      return dedupeAndSortSources(rawSources);
    }
  }

  /// Get external subtitles for a movie or TV episode
  Future<List<SubtitleOption>> getSubtitles({
    required String subjectId,
    String? resourceId,
    int season = 0,
    int episode = 0,
  }) async {
    final subs = <SubtitleOption>[];
    final Set<String> seenUrls = {};

    void parseCaptions(dynamic captions) {
      if (captions is! List) return;
      for (final cap in captions) {
        if (cap is! Map) continue;
        final url = cap['url']?.toString();
        if (url == null || url.isEmpty || !seenUrls.add(url)) continue;
        if (url.contains('aa348f2541d13ffe')) continue;

        final size = _parseInt(cap['size']) ?? 0;
        if (size > 0 && size <= 50) {
          continue; // Filter placeholder dummy captions
        }

        final rawName = (cap['lanName'] ?? cap['lan'] ?? 'Unknown').toString();
        final rawLang = (cap['lan'] ?? 'en').toString();
        if (rawName.toLowerCase() == 'in' && (size == 0 || size <= 100)) {
          continue;
        }

        subs.add(SubtitleOption(language: rawLang, name: rawName, url: url));
      }
    }

    try {
      // 1. If a resourceId was provided, query get-ext-captions directly
      if (resourceId != null && resourceId.isNotEmpty) {
        final res = await _client.get(
          MovieBoxEndpoints.extCaptionsPath(subjectId, resourceId),
        );
        if (res is Map && res['extCaptions'] != null) {
          parseCaptions(res['extCaptions']);
        }
      }

      // 2. If no valid subtitles found (or resourceId was an ephemeral stream ID),
      // fallback to the resource endpoint to fetch genuine media resource captions
      if (subs.isEmpty) {
        final isEpisode = season > 0 || episode > 0;
        final resPath = isEpisode
            ? MovieBoxEndpoints.episodeResourcePath(subjectId, season, episode)
            : MovieBoxEndpoints.resourcePagePath(
                subjectId,
                page: 1,
                perPage: 5,
              );

        final rRes = await _client.get(resPath);
        final resourceItems = _extractResourceList(rRes);
        for (final item in resourceItems) {
          if (item is! Map) continue;

          // Some items embed extCaptions directly
          if (item['extCaptions'] is List &&
              (item['extCaptions'] as List).isNotEmpty) {
            parseCaptions(item['extCaptions']);
          }

          // Query get-ext-captions with authentic media resourceId
          final rId = item['resourceId']?.toString() ?? item['id']?.toString();
          if (rId != null && rId != resourceId) {
            try {
              final capRes = await _client.get(
                MovieBoxEndpoints.extCaptionsPath(subjectId, rId),
              );
              if (capRes is Map && capRes['extCaptions'] != null) {
                parseCaptions(capRes['extCaptions']);
              }
            } catch (_) {}
          }

          if (subs.isNotEmpty) break;
        }
      }

      return subs;
    } catch (e) {
      debugPrint('MovieBox getSubtitles error: $e');
      return subs;
    }
  }
}
