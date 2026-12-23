/// MovieBox visitor API endpoint templates.
///
/// Kept in one place so `tool/update_moviebox_api.dart` can compare them with
/// the endpoints listed in upstream `src/providers/moviebox/mod.rs`.
class MovieBoxEndpoints {
  MovieBoxEndpoints._();

  static const String visitorLogin =
      '/wefeed-mobile-bff/user-api/visitor-login';
  static const String homepage = '/wefeed-mobile-bff/tab-operating';
  static const String search = '/wefeed-mobile-bff/subject-api/search/v2';
  static const String subjectGet = '/wefeed-mobile-bff/subject-api/get';
  static const String seasonInfo = '/wefeed-mobile-bff/subject-api/season-info';
  static const String playInfo = '/wefeed-mobile-bff/subject-api/play-info/v2';
  static const String resource = '/wefeed-mobile-bff/subject-api/resource';
  static const String resourceV2 = '/wefeed-mobile-bff/subject-api/resource/v2';
  static const String resourcePosition =
      '/wefeed-mobile-bff/subject-api/resource-position/v2';
  static const String extCaptions =
      '/wefeed-mobile-bff/subject-api/get-ext-captions';

  static const List<String> all = [
    visitorLogin,
    homepage,
    search,
    subjectGet,
    seasonInfo,
    playInfo,
    resource,
    resourceV2,
    resourcePosition,
    extCaptions,
  ];

  static String homepagePath({required int page, required String tabId}) =>
      '$homepage?page=$page&tabId=$tabId&version=';

  static String subjectGetPath(String subjectId) =>
      '$subjectGet?subjectId=${Uri.encodeQueryComponent(subjectId)}';

  static String seasonInfoPath(String subjectId) =>
      '$seasonInfo?subjectId=${Uri.encodeQueryComponent(subjectId)}';

  static String playInfoPath(
    String subjectId, {
    int season = 0,
    int episode = 0,
  }) {
    final id = Uri.encodeQueryComponent(subjectId);
    if (season == 0 && episode == 0) return '$playInfo?subjectId=$id';
    return '$playInfo?subjectId=$id&se=$season&ep=$episode';
  }

  /// Exact-episode listing used by upstream MovieBox-TUI (`resource/v2`).
  static String episodeResourcePath(String subjectId, int season, int episode) {
    final id = Uri.encodeQueryComponent(subjectId);
    return '$resourceV2?subjectId=$id&page=1&perPage=20&all=0'
        '&startPosition=1&endPosition=1&pagerMode=2&resolution=0'
        '&se=$season&epFrom=$episode&epTo=$episode&isVip=true';
  }

  /// Legacy resource listing used for movies and as episode fallback.
  static String resourcePagePath(
    String subjectId, {
    int page = 1,
    int season = 0,
    int episode = 0,
    int perPage = 20,
  }) {
    final id = Uri.encodeQueryComponent(subjectId);
    if (season == 0 && episode == 0) {
      return '$resource?subjectId=$id&page=$page&perPage=$perPage';
    }
    return '$resource?subjectId=$id&se=$season&ep=$episode'
        '&page=$page&perPage=$perPage';
  }

  /// Recovers the real signed file behind a placeholder resource link.
  static String resourcePositionPath({
    required String subjectId,
    required String resourceId,
    required String failedUrl,
  }) {
    final query = Uri(
      queryParameters: {
        'subjectId': subjectId,
        'resourceId': resourceId,
        'failUrl': failedUrl,
        'failCode': '404',
        'resourceNum': '0',
        'isVip': 'true',
      },
    ).query;
    return '$resourcePosition?$query';
  }

  static String extCaptionsPath(String subjectId, String resourceId) {
    final id = Uri.encodeQueryComponent(subjectId);
    final rid = Uri.encodeQueryComponent(resourceId);
    return '$extCaptions?subjectId=$id&resourceId=$rid';
  }
}
