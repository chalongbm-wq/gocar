import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../services/driving_state_service.dart';
import '../services/unified_media_controller.dart';

class _PopularSite {
  const _PopularSite({
    required this.title,
    required this.url,
    required this.badgeText,
    required this.bgColor,
    required this.fgColor,
    this.icon,
  });

  final String title;
  final String url;
  final String badgeText;
  final Color bgColor;
  final Color fgColor;
  final IconData? icon;
}

class _VisitedSite {
  const _VisitedSite({
    required this.title,
    required this.url,
  });

  final String title;
  final String url;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'url': url,
      };

  static _VisitedSite? fromJson(Map<String, dynamic> json) {
    final String url = (json['url'] as String? ?? '').trim();
    if (url.isEmpty) {
      return null;
    }
    final String title = (json['title'] as String? ?? '').trim();
    return _VisitedSite(title: title.isNotEmpty ? title : url, url: url);
  }
}

class _BrowserTab {
  _BrowserTab({
    required this.id,
    this.title = 'New Tab',
  });

  final String id;
  String title;
  String url = '';
  bool showingHome = true;
  bool canGoBack = false;
  bool canGoForward = false;
  final ValueNotifier<int> loadingProgress = ValueNotifier<int>(0);
  bool needsExternalAuthHint = false;
  bool needsRecovery = false;
  bool isRecovering = false;
  String? lastLoadError;
  int renderRevision = 0;
  WebViewController? controller;

  void dispose() {
    loadingProgress.dispose();
  }
}

/// Clean iOS-style Car Browser with:
/// - Crisp light/dark adaptive design matching modern iOS Browser layout
/// - Multi-tab switcher + Recently Visited persistence
/// - 4-column Popular Sites grid (Google, YouTube, Netflix, Viu, iQIYI, WeTV, etc.)
/// - Official SFSafariViewController / Chrome Custom Tabs handoff for Google/Gmail login
/// - Driver Mode speed safety shield
class CarBrowserScreen extends StatefulWidget {
  const CarBrowserScreen({
    super.key,
    required this.drivingStateService,
    required this.onSwitchToAudio,
    this.unifiedMediaController,
    this.externalUrlRequest,
    this.isActive = true,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.onOpenControlSheet,
  });

  final DrivingStateService drivingStateService;
  final VoidCallback onSwitchToAudio;
  final UnifiedMediaController? unifiedMediaController;
  final ValueNotifier<String?>? externalUrlRequest;
  final bool isActive;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onOpenControlSheet;

  /// Normalizes user input into a valid HTTPS URL or Google search query.
  static Uri normalizeInputToUri(String rawInput) {
    final String trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return Uri.parse('https://www.google.com');
    }
    if (trimmed.startsWith('https://') || trimmed.startsWith('http://')) {
      return Uri.tryParse(trimmed) ??
          Uri.https('www.google.com', '/search', <String, String>{'q': trimmed});
    }
    final bool looksLikeDomain =
        !trimmed.contains(' ') && trimmed.contains('.');
    if (looksLikeDomain) {
      return Uri.parse('https://$trimmed');
    }
    return Uri.https(
      'www.google.com',
      '/search',
      <String, String>{'q': trimmed},
    );
  }

  /// Detects Google OAuth / Gmail sign-in hosts that require official Safari / Chrome Custom Tabs.
  static bool isGoogleAuthUrl(String url) {
    final Uri? uri = Uri.tryParse(url);
    final String host = (uri?.host ?? '').toLowerCase();
    return host == 'accounts.google.com' ||
        host.endsWith('.accounts.google.com') ||
        host == 'mail.google.com';
  }

  /// Returns true when iOS/Android reports that the WebView content process died.
  static bool isProcessTerminatedError(WebResourceErrorType? type) {
    return type == WebResourceErrorType.webContentProcessTerminated ||
        type == WebResourceErrorType.webViewInvalidated;
  }

  /// Evaluates the DOM health probe (`"<href>|<bodyChildCount>"`) run on app resume.
  /// Returns `true` when the WebView silently lost its page (e.g. iOS Jetsam cleared
  /// `WKWebContentProcess` while backgrounded) and needs automatic recovery.
  static bool isBlankDomProbeResult(Object? rawResult) {
    if (rawResult == null) {
      return true;
    }
    String text = rawResult.toString().trim();
    if (text.length >= 2 &&
        ((text.startsWith('"') && text.endsWith('"')) ||
            (text.startsWith("'") && text.endsWith("'")))) {
      text = text.substring(1, text.length - 1).trim();
    }
    if (text.isEmpty || text == 'null' || text == 'undefined') {
      return true;
    }
    final int sep = text.lastIndexOf('|');
    if (sep < 0) {
      return true;
    }
    final String href = text.substring(0, sep).trim().toLowerCase();
    final int childCount = int.tryParse(text.substring(sep + 1).trim()) ?? 0;
    if (href.isEmpty || href == 'about:blank' || childCount <= 0) {
      return true;
    }
    return false;
  }

  @override
  State<CarBrowserScreen> createState() => _CarBrowserScreenState();
}

class _CarBrowserScreenState extends State<CarBrowserScreen>
    with WidgetsBindingObserver {
  static const String _recentsPrefsKey = 'gocar_browser_recents_v1';

  static const List<_PopularSite> _popularSites = <_PopularSite>[
    _PopularSite(
      title: 'Google',
      url: 'https://www.google.com',
      badgeText: 'G',
      bgColor: Color(0xFFFFFFFF),
      fgColor: Color(0xFF4285F4),
    ),
    _PopularSite(
      title: 'YouTube',
      url: 'https://m.youtube.com',
      badgeText: '',
      bgColor: Color(0xFFFF0000),
      fgColor: Colors.white,
      icon: Icons.play_arrow_rounded,
    ),
    _PopularSite(
      title: 'Telegram',
      url: 'https://web.telegram.org',
      badgeText: '',
      bgColor: Color(0xFF229ED9),
      fgColor: Colors.white,
      icon: Icons.send_rounded,
    ),
    _PopularSite(
      title: 'Netflix',
      url: 'https://www.netflix.com',
      badgeText: 'N',
      bgColor: Color(0xFF141414),
      fgColor: Color(0xFFE50914),
    ),
    _PopularSite(
      title: 'Viu',
      url: 'https://www.viu.com',
      badgeText: '',
      bgColor: Color(0xFFFFC107),
      fgColor: Colors.white,
      icon: Icons.chevron_right_rounded,
    ),
    _PopularSite(
      title: 'iQIYI',
      url: 'https://www.iq.com',
      badgeText: 'iQIYI',
      bgColor: Color(0xFF00CC4C),
      fgColor: Colors.white,
    ),
    _PopularSite(
      title: 'WeTV',
      url: 'https://wetv.vip',
      badgeText: 'WeTV',
      bgColor: Color(0xFFFF7A00),
      fgColor: Colors.white,
    ),
    _PopularSite(
      title: 'Prime Video',
      url: 'https://www.primevideo.com',
      badgeText: 'prime',
      bgColor: Color(0xFF00A8E1),
      fgColor: Colors.white,
    ),
    _PopularSite(
      title: 'Disney+',
      url: 'https://www.disneyplus.com',
      badgeText: 'Disney+',
      bgColor: Color(0xFF0B2545),
      fgColor: Color(0xFF67E8F9),
    ),
    _PopularSite(
      title: 'Max',
      url: 'https://www.max.com',
      badgeText: 'MAX',
      bgColor: Color(0xFF0F172A),
      fgColor: Colors.white,
    ),
    _PopularSite(
      title: 'TikTok',
      url: 'https://www.tiktok.com',
      badgeText: '',
      bgColor: Color(0xFF000000),
      fgColor: Color(0xFF25F4EE),
      icon: Icons.music_note_rounded,
    ),
    _PopularSite(
      title: 'Instagram',
      url: 'https://www.instagram.com',
      badgeText: '',
      bgColor: Color(0xFFE1306C),
      fgColor: Colors.white,
      icon: Icons.camera_alt_rounded,
    ),
    _PopularSite(
      title: 'Apple TV',
      url: 'https://tv.apple.com',
      badgeText: 'tv',
      bgColor: Color(0xFF1C1C1E),
      fgColor: Colors.white,
    ),
    _PopularSite(
      title: 'YT Music',
      url: 'https://music.youtube.com',
      badgeText: '',
      bgColor: Color(0xFFFF0033),
      fgColor: Colors.white,
      icon: Icons.play_circle_outline_rounded,
    ),
    _PopularSite(
      title: 'Spotify',
      url: 'https://open.spotify.com',
      badgeText: '',
      bgColor: Color(0xFF1DB954),
      fgColor: Colors.white,
      icon: Icons.graphic_eq_rounded,
    ),
    _PopularSite(
      title: 'TuneIn',
      url: 'https://tunein.com',
      badgeText: 'TI',
      bgColor: Color(0xFF1C203C),
      fgColor: Colors.white,
    ),
    _PopularSite(
      title: 'PlugShare',
      url: 'https://www.plugshare.com',
      badgeText: '',
      bgColor: Color(0xFF059669),
      fgColor: Colors.white,
      icon: Icons.ev_station_rounded,
    ),
  ];

  final TextEditingController _urlController = TextEditingController();
  final List<_BrowserTab> _tabs = <_BrowserTab>[
    _BrowserTab(id: 'tab_1', title: 'Browser'),
  ];
  int _activeTabIndex = 0;
  List<_VisitedSite> _recentlyVisited = const <_VisitedSite>[
    _VisitedSite(title: 'YouTube', url: 'https://m.youtube.com'),
  ];

  bool _isAppResumed = true;
  bool _checkingResumeHealth = false;
  bool _mediaWasPlayingBeforeBackground = false;

  _BrowserTab get _activeTab => _tabs[_activeTabIndex];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.externalUrlRequest?.addListener(_handleExternalUrlRequest);
    widget.unifiedMediaController?.registerBrowserActions(
      MediaSourceActions(
        togglePlayPause: _remoteToggleWebMedia,
        skipNext: _remoteSkipNextWebMedia,
        skipPrevious: _remoteSkipPrevWebMedia,
      ),
    );
    _loadRecentlyVisited();
  }

  @override
  void didUpdateWidget(covariant CarBrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.externalUrlRequest != widget.externalUrlRequest) {
      oldWidget.externalUrlRequest?.removeListener(_handleExternalUrlRequest);
      widget.externalUrlRequest?.addListener(_handleExternalUrlRequest);
    }
    if (!oldWidget.isActive && widget.isActive) {
      _verifyAndRecoverActiveTabOnResume();
    } else if (oldWidget.isActive && !widget.isActive) {
      // User switched from Browser to Home/Video -> immediately sync active web
      // song/video metadata so Home Launcher center controls reflect it right away!
      _syncBrowserMediaToUnifiedController(forceActivateIfHasMedia: true);
    }
  }

  Future<void> _syncBrowserMediaToUnifiedController({
    bool forceActivateIfHasMedia = false,
  }) async {
    final UnifiedMediaController? unified = widget.unifiedMediaController;
    final _BrowserTab tab = _activeTab;
    if (unified == null || tab.showingHome || tab.controller == null) {
      return;
    }
    try {
      final Object raw = await tab.controller!
          .runJavaScriptReturningResult('''
        (function() {
          var els = Array.from(document.querySelectorAll('video, audio'));
          var active = els.find(function(m) { return !m.paused && !m.ended && m.readyState >= 1; })
            || els.find(function(m) { return m.readyState >= 1 || m.duration > 0; })
            || els[0];
          var hasMedia = !!active;
          var playing = !!(active && !active.paused && !active.ended);
          var ms = (navigator.mediaSession && navigator.mediaSession.metadata) || null;
          var title = (ms && ms.title) ? ms.title : (document.title || '');
          var artist = (ms && ms.artist) ? ms.artist : (location.hostname || '').replace(/^www\\.|^m\\./, '');
          return JSON.stringify({ hasMedia: hasMedia, playing: playing, title: title, artist: artist });
        })()
      ''').timeout(const Duration(seconds: 2));

      String jsonStr = raw.toString().trim();
      if (jsonStr.startsWith('"') && jsonStr.endsWith('"')) {
        jsonStr = jsonDecode(jsonStr) as String;
      }
      final Map<String, dynamic> info =
          jsonDecode(jsonStr) as Map<String, dynamic>;
      final bool hasMedia = info['hasMedia'] == true;
      final bool playing = info['playing'] == true;
      String title = (info['title'] as String? ?? '').trim();
      title = title.replaceAll(RegExp(r'\s*-\s*YouTube$'), '').trim();
      if (title.isEmpty) {
        title = tab.title;
      }
      final String artist = (info['artist'] as String? ?? '').trim();
      if (playing || (hasMedia && forceActivateIfHasMedia)) {
        unified.reportBrowserMediaState(
          title: title,
          subtitle: artist.isNotEmpty ? artist : 'Browser',
          isPlaying: playing,
          activate: playing || forceActivateIfHasMedia,
        );
      }
    } catch (_) {}
  }

  Future<void> _remoteToggleWebMedia() async {
    final _BrowserTab tab = _activeTab;
    if (tab.showingHome || tab.controller == null) return;
    try {
      final Object raw = await tab.controller!.runJavaScriptReturningResult('''
        (function() {
          var els = Array.from(document.querySelectorAll('video, audio'));
          var m = els.find(function(x) { return !x.paused && !x.ended; })
            || els.find(function(x) { return x.readyState >= 1 || x.duration > 0; })
            || els[0];
          if (!m) {
            var btn = document.querySelector('.ytp-play-button, button[aria-label*="Play"], button[aria-label*="Pause"], [data-testid="control-button-playpause"]');
            if (btn) { btn.click(); return 'toggled'; }
            return 'none';
          }
          if (m.paused || m.ended) {
            var p = m.play();
            if (p && p.catch) p.catch(function(){});
            return 'playing';
          } else {
            m.pause();
            return 'paused';
          }
        })()
      ''').timeout(const Duration(seconds: 2));
      final String res = raw.toString().replaceAll('"', '').trim();
      if (res == 'playing' || res == 'paused') {
        widget.unifiedMediaController?.reportBrowserMediaState(
          title: widget.unifiedMediaController!.state.value.title,
          subtitle: widget.unifiedMediaController!.state.value.subtitle,
          isPlaying: res == 'playing',
          activate: true,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await _syncBrowserMediaToUnifiedController(forceActivateIfHasMedia: true);
    } catch (_) {}
  }

  Future<void> _remoteSkipNextWebMedia() async {
    final _BrowserTab tab = _activeTab;
    if (tab.showingHome || tab.controller == null) return;
    try {
      await tab.controller!.runJavaScript('''
        (function() {
          var selectors = [
            'a.ytp-next-button',
            'button.ytp-next-button',
            'button[aria-label="Next video"]',
            'button[aria-label="Next"]',
            'button[aria-label*="Next"]',
            'button[aria-label*="ถัดไป"]',
            'ytmusic-player-bar .next-button',
            '[data-testid="control-button-skip-forward"]',
            '.icon-button[aria-label*="Next"]'
          ];
          for (var i = 0; i < selectors.length; i++) {
            var el = document.querySelector(selectors[i]);
            if (el && !el.disabled) {
              el.click();
              return;
            }
          }
          var v = document.querySelector('video, audio');
          if (v && isFinite(v.duration) && v.duration > 0) {
            v.currentTime = Math.min(v.duration - 0.5, v.currentTime + 15);
          } else {
            history.forward();
          }
        })();
      ''');
      await Future<void>.delayed(const Duration(milliseconds: 900));
      await _syncBrowserMediaToUnifiedController(forceActivateIfHasMedia: true);
    } catch (_) {}
  }

  Future<void> _remoteSkipPrevWebMedia() async {
    final _BrowserTab tab = _activeTab;
    if (tab.showingHome || tab.controller == null) return;
    try {
      await tab.controller!.runJavaScript('''
        (function() {
          var v = document.querySelector('video, audio');
          if (v && v.currentTime > 4.0) {
            v.currentTime = 0;
            return;
          }
          var selectors = [
            'a.ytp-prev-button',
            'button.ytp-prev-button',
            'button[aria-label="Previous video"]',
            'button[aria-label="Previous"]',
            'button[aria-label*="Previous"]',
            'button[aria-label*="ก่อนหน้า"]',
            'ytmusic-player-bar .previous-button',
            '[data-testid="control-button-skip-back"]'
          ];
          for (var i = 0; i < selectors.length; i++) {
            var el = document.querySelector(selectors[i]);
            if (el && !el.disabled) {
              el.click();
              return;
            }
          }
          if (v) {
            v.currentTime = Math.max(0, v.currentTime - 15);
          } else {
            history.back();
          }
        })();
      ''');
      await Future<void>.delayed(const Duration(milliseconds: 900));
      await _syncBrowserMediaToUnifiedController(forceActivateIfHasMedia: true);
    } catch (_) {}
  }

  void _handleExternalUrlRequest() {
    final String? requested = widget.externalUrlRequest?.value;
    if (requested == null || requested.trim().isEmpty) {
      return;
    }
    widget.externalUrlRequest?.value = null;
    _navigateTo(requested);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.externalUrlRequest?.removeListener(_handleExternalUrlRequest);
    for (final _BrowserTab tab in _tabs) {
      tab.dispose();
    }
    _urlController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isAppResumed = true;
      _mediaWasPlayingBeforeBackground = false;
      _verifyAndRecoverActiveTabOnResume();
    } else if (state == AppLifecycleState.inactive) {
      _captureWebMediaPlayingState();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _isAppResumed = false;
      _resumeWebMediaIfInterruptedOnBackground();
    } else if (state == AppLifecycleState.detached) {
      _isAppResumed = false;
    }
  }

  Future<void> _captureWebMediaPlayingState() async {
    final _BrowserTab tab = _activeTab;
    if (tab.showingHome || tab.controller == null) {
      _mediaWasPlayingBeforeBackground = false;
      return;
    }
    try {
      final Object result = await tab.controller!
          .runJavaScriptReturningResult(
            "Array.from(document.querySelectorAll('video, audio')).some(function(m){return !m.paused && !m.ended && m.readyState >= 2;}) ? '1' : '0'",
          )
          .timeout(const Duration(milliseconds: 500));
      final String text = result.toString().replaceAll('"', '').trim();
      if (text == '1' || text == 'true') {
        _mediaWasPlayingBeforeBackground = true;
      }
    } catch (_) {}
  }

  Future<void> _resumeWebMediaIfInterruptedOnBackground() async {
    final _BrowserTab tab = _activeTab;
    if (!_mediaWasPlayingBeforeBackground ||
        tab.showingHome ||
        tab.controller == null) {
      return;
    }
    const String resumeJs = '''
      (function() {
        var els = document.querySelectorAll('video, audio');
        for (var i = 0; i < els.length; i++) {
          var m = els[i];
          if (m.paused && !m.ended && m.readyState >= 2) {
            var p = m.play();
            if (p && p.catch) { p.catch(function(){}); }
          }
        }
      })();
    ''';
    for (final int delayMs in const <int>[120, 450]) {
      await Future<void>.delayed(Duration(milliseconds: delayMs));
      if (!mounted || _isAppResumed || !_mediaWasPlayingBeforeBackground) {
        return;
      }
      try {
        await tab.controller?.runJavaScript(resumeJs);
      } catch (_) {}
    }
  }

  /// Checks whether iOS/Android killed the underlying WebView content process
  /// while the app was backgrounded, and smoothly recreates & reloads the tab
  /// back to its last URL without touching healthy live tabs.
  Future<void> _verifyAndRecoverActiveTabOnResume() async {
    if (_checkingResumeHealth || !mounted) {
      return;
    }
    final _BrowserTab tab = _activeTab;
    if (tab.showingHome || tab.url.isEmpty) {
      return;
    }
    if (tab.needsRecovery || tab.controller == null) {
      await _recoverTab(tab);
      return;
    }

    _checkingResumeHealth = true;
    try {
      // Give iOS WebKit a brief beat to settle after foregrounding.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted || !_isAppResumed || !identical(tab, _activeTab)) {
        return;
      }
      if (tab.needsRecovery || tab.controller == null) {
        await _recoverTab(tab);
        return;
      }

      final WebViewController controller = tab.controller!;
      final String? liveUrl = await controller
          .currentUrl()
          .timeout(const Duration(seconds: 2));
      if (liveUrl == null ||
          liveUrl.trim().isEmpty ||
          liveUrl.trim().toLowerCase() == 'about:blank') {
        await _recoverTab(tab);
        return;
      }

      final Object domProbe = await controller
          .runJavaScriptReturningResult(
            "(location.href || '') + '|' + (document.body ? document.body.children.length : 0)",
          )
          .timeout(const Duration(seconds: 2));
      if (CarBrowserScreen.isBlankDomProbeResult(domProbe)) {
        await _recoverTab(tab);
      }
    } catch (_) {
      // Timeout or PlatformException indicates a dead/invalidated WKWebView process.
      if (mounted && _isAppResumed && identical(tab, _activeTab)) {
        await _recoverTab(tab);
      }
    } finally {
      _checkingResumeHealth = false;
    }
  }

  /// Rebuilds a fresh native WebViewController (new renderRevision key) and
  /// reloads the tab's URL so a terminated iOS WKWebContentProcess recovers 100%.
  Future<void> _recoverTab(_BrowserTab tab) async {
    if (!mounted || tab.showingHome || tab.url.isEmpty || tab.isRecovering) {
      return;
    }
    final Uri target = CarBrowserScreen.normalizeInputToUri(tab.url);
    setState(() {
      tab.isRecovering = true;
      tab.needsRecovery = false;
      tab.lastLoadError = null;
      tab.loadingProgress.value = 12;
      tab.controller = null;
      tab.renderRevision += 1;
    });

    final WebViewController fresh = _ensureTabController(tab);
    if (mounted) {
      setState(() {});
    }
    try {
      await fresh.loadRequest(target);
    } finally {
      if (mounted) {
        setState(() => tab.isRecovering = false);
      }
    }
  }

  Future<void> _reloadActiveTab() async {
    final _BrowserTab tab = _activeTab;
    if (tab.showingHome || tab.url.isEmpty) {
      return;
    }
    if (tab.needsRecovery || tab.controller == null) {
      await _recoverTab(tab);
      return;
    }
    setState(() {
      tab.lastLoadError = null;
      tab.loadingProgress.value = 15;
    });
    try {
      final String? liveUrl = await tab.controller!
          .currentUrl()
          .timeout(const Duration(seconds: 2));
      if (liveUrl == null ||
          liveUrl.trim().isEmpty ||
          liveUrl.trim().toLowerCase() == 'about:blank') {
        await _recoverTab(tab);
      } else {
        await tab.controller!.reload();
      }
    } catch (_) {
      await _recoverTab(tab);
    }
  }

  Future<void> _loadRecentlyVisited() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_recentsPrefsKey);
      if (raw == null || raw.isEmpty) {
        return;
      }
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      final List<_VisitedSite> parsed = decoded
          .whereType<Map<String, dynamic>>()
          .map(_VisitedSite.fromJson)
          .whereType<_VisitedSite>()
          .toList();
      if (parsed.isNotEmpty && mounted) {
        setState(() => _recentlyVisited = parsed);
      }
    } catch (_) {
      // Keep default recently visited item.
    }
  }

  Future<void> _recordVisited(String title, String url) async {
    final List<_VisitedSite> next = List<_VisitedSite>.from(_recentlyVisited)
      ..removeWhere((_VisitedSite e) => e.url == url)
      ..insert(0, _VisitedSite(title: title, url: url));
    if (next.length > 8) {
      next.removeRange(8, next.length);
    }
    if (mounted) {
      setState(() => _recentlyVisited = next);
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _recentsPrefsKey,
        jsonEncode(next.map((_VisitedSite e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  WebViewController _ensureTabController(_BrowserTab tab) {
    if (tab.controller != null) {
      return tab.controller!;
    }

    // Enable inline media playback & unmuted autoplay on iOS WKWebView so
    // rotating iPhone while watching YouTube NEVER loses video surface or sound!
    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final WebViewController controller =
        WebViewController.fromPlatformCreationParams(params)
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (mounted) {
              tab.loadingProgress.value = progress;
            }
          },
          onPageStarted: (String url) {
            if (!mounted) {
              return;
            }
            setState(() {
              if (url.isNotEmpty && url.toLowerCase() != 'about:blank') {
                tab.url = url;
              }
              tab.lastLoadError = null;
              tab.needsRecovery = false;
              tab.needsExternalAuthHint =
                  CarBrowserScreen.isGoogleAuthUrl(url);
              if (identical(tab, _activeTab) && tab.url.isNotEmpty) {
                _urlController.text = tab.url;
              }
            });
            Future<void>.delayed(const Duration(milliseconds: 500), () {
              if (mounted && identical(tab, _activeTab)) {
                _syncBrowserMediaToUnifiedController();
              }
            });
          },
          onUrlChange: (UrlChange change) async {
            final String? nextUrl = change.url;
            final bool back = await tab.controller?.canGoBack() ?? false;
            final bool fwd = await tab.controller?.canGoForward() ?? false;
            if (!mounted) {
              return;
            }
            setState(() {
              if (nextUrl != null &&
                  nextUrl.isNotEmpty &&
                  nextUrl.toLowerCase() != 'about:blank') {
                tab.url = nextUrl;
                tab.needsExternalAuthHint =
                    CarBrowserScreen.isGoogleAuthUrl(nextUrl);
                if (identical(tab, _activeTab)) {
                  _urlController.text = nextUrl;
                }
              }
              tab.canGoBack = back;
              tab.canGoForward = fwd;
            });
            Future<void>.delayed(const Duration(milliseconds: 500), () {
              if (mounted && identical(tab, _activeTab)) {
                _syncBrowserMediaToUnifiedController();
              }
            });
          },
          onPageFinished: (String url) async {
            final bool back = await tab.controller?.canGoBack() ?? false;
            final bool fwd = await tab.controller?.canGoForward() ?? false;
            final String? pageTitle = await tab.controller?.getTitle();
            if (!mounted) {
              return;
            }
            setState(() {
              if (url.isNotEmpty && url.toLowerCase() != 'about:blank') {
                tab.url = url;
              }
              tab.title = (pageTitle != null && pageTitle.trim().isNotEmpty)
                  ? pageTitle.trim()
                  : (Uri.tryParse(tab.url)?.host ?? 'Web');
              tab.canGoBack = back;
              tab.canGoForward = fwd;
              tab.loadingProgress.value = 100;
              tab.lastLoadError = null;
              tab.needsRecovery = false;
              tab.needsExternalAuthHint =
                  CarBrowserScreen.isGoogleAuthUrl(tab.url);
              if (identical(tab, _activeTab) && tab.url.isNotEmpty) {
                _urlController.text = tab.url;
              }
            });
            Future<void>.delayed(const Duration(milliseconds: 500), () {
              if (mounted && identical(tab, _activeTab)) {
                _syncBrowserMediaToUnifiedController();
              }
            });
          },
          onWebResourceError: (WebResourceError error) {
            if (!mounted) {
              return;
            }
            if (CarBrowserScreen.isProcessTerminatedError(error.errorType)) {
              tab.needsRecovery = true;
              if (_isAppResumed && identical(tab, _activeTab)) {
                _recoverTab(tab);
              }
              return;
            }
            if (error.isForMainFrame == true && error.errorCode != -999) {
              setState(() {
                tab.loadingProgress.value = 100;
                tab.lastLoadError = error.description.isNotEmpty
                    ? error.description
                    : 'โหลดหน้าเว็บไม่สำเร็จ';
              });
            }
          },
        ),
      );
    tab.controller = controller;
    return controller;
  }

  Future<void> _navigateTo(String rawInput, {String? friendlyTitle}) async {
    final Uri target = CarBrowserScreen.normalizeInputToUri(rawInput);
    final String targetUrl = target.toString();

    // If user directly opens Gmail / Google Accounts, open in official
    // SFSafariViewController (iOS) / Chrome Custom Tabs (Android) so Google Sign-In works!
    if (CarBrowserScreen.isGoogleAuthUrl(targetUrl)) {
      await _openInOfficialSafariOrChrome(target);
      return;
    }

    final _BrowserTab tab = _activeTab;
    final WebViewController controller = _ensureTabController(tab);
    final String title = friendlyTitle ?? target.host.replaceFirst('www.', '');

    setState(() {
      tab.showingHome = false;
      tab.url = targetUrl;
      tab.title = title;
      tab.loadingProgress.value = 10;
      tab.needsExternalAuthHint = false;
      _urlController.text = targetUrl;
    });

    _recordVisited(title, targetUrl);
    await controller.loadRequest(target);
  }

  /// Opens [uri] inside official iOS `SFSafariViewController` / Android Chrome Custom Tabs.
  /// Required by Google OAuth policy for Gmail / Google Account login.
  Future<void> _openInOfficialSafariOrChrome(Uri uri) async {
    final bool launched = await launchUrl(
      uri,
      mode: LaunchMode.inAppBrowserView,
    );
    if (!launched && mounted) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openNewTab() {
    setState(() {
      _tabs.add(
        _BrowserTab(
          id: 'tab_${DateTime.now().millisecondsSinceEpoch}',
          title: 'New Tab',
        ),
      );
      _activeTabIndex = _tabs.length - 1;
      _urlController.clear();
    });
  }

  void _switchToTab(int index) {
    if (index < 0 || index >= _tabs.length) {
      return;
    }
    setState(() {
      _activeTabIndex = index;
      _urlController.text = _activeTab.showingHome ? '' : _activeTab.url;
    });
    if (!_activeTab.showingHome && _activeTab.url.isNotEmpty) {
      _verifyAndRecoverActiveTabOnResume();
    }
  }

  void _closeTab(int index) {
    if (_tabs.length <= 1) {
      setState(() {
        _activeTab.showingHome = true;
        _activeTab.url = '';
        _activeTab.title = 'Browser';
        _activeTab.needsExternalAuthHint = false;
        _urlController.clear();
      });
      return;
    }
    setState(() {
      final _BrowserTab removed = _tabs.removeAt(index);
      removed.dispose();
      if (_activeTabIndex >= _tabs.length) {
        _activeTabIndex = _tabs.length - 1;
      }
      _urlController.text = _activeTab.showingHome ? '' : _activeTab.url;
    });
  }

  Future<void> _openTabsSheet() async {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: isDark ? const Color(0xFF11192B) : Colors.white,
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        'แท็บที่เปิดอยู่ (${_tabs.length})',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: () {
                          _openNewTab();
                          Navigator.of(ctx).pop();
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('เปิดแท็บใหม่'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (int i = 0; i < _tabs.length; i++)
                    ListTile(
                      selected: i == _activeTabIndex,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: Icon(
                        _tabs[i].showingHome
                            ? Icons.home_rounded
                            : Icons.public_rounded,
                        color: i == _activeTabIndex
                            ? const Color(0xFF16A34A)
                            : null,
                      ),
                      title: Text(
                        _tabs[i].showingHome ? 'หน้าหลัก Browser' : _tabs[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: _tabs[i].url.isNotEmpty
                          ? Text(
                              _tabs[i].url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            )
                          : null,
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _closeTab(i);
                          setSheetState(() {});
                        },
                      ),
                      onTap: () {
                        _switchToTab(i);
                        Navigator.of(ctx).pop();
                      },
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  _PopularSite? _findPopularSiteByUrl(String url) {
    final String lower = url.toLowerCase();
    for (final _PopularSite s in _popularSites) {
      final String host =
          Uri.tryParse(s.url)?.host.replaceFirst('www.', '').replaceFirst('m.', '') ?? '';
      if (host.isNotEmpty && lower.contains(host)) {
        return s;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    // Listen only to videoAllowed (flips on stop <-> moving cutoff) so continuous
    // GPS speed ticks while driving never rebuild the active WebView surface!
    return ValueListenableBuilder<bool>(
      valueListenable: widget.drivingStateService.videoAllowed,
      builder: (BuildContext context, bool allowed, _) {
        final _BrowserTab tab = _activeTab;

        return Stack(
          children: <Widget>[
            Container(
              color: isDark ? const Color(0xFF070B14) : Colors.white,
              child: Column(
                children: <Widget>[
                  if (!widget.isFullscreen && !tab.showingHome)
                    _buildWebActiveToolbar(tab, allowed, isDark),
                  if (!tab.showingHome)
                    ValueListenableBuilder<int>(
                      valueListenable: tab.loadingProgress,
                      builder: (_, int progress, __) {
                        if (progress <= 0 || progress >= 100) {
                          return const SizedBox.shrink();
                        }
                        return LinearProgressIndicator(
                          value: progress / 100.0,
                          minHeight: 2.5,
                          color: const Color(0xFF16A34A),
                          backgroundColor: Colors.black12,
                        );
                      },
                    ),
                  // Helpful official Safari/Chrome login banner whenever Google Auth is hit!
                  if (!tab.showingHome && tab.needsExternalAuthHint)
                    _buildGoogleAuthSafariBanner(tab),
                  if (!tab.showingHome && tab.lastLoadError != null)
                    _buildLoadErrorBanner(tab),
                  Expanded(
                    child: tab.showingHome
                        ? _buildIosStyleBrowserHome(isDark, allowed)
                        : (tab.controller != null
                            ? RepaintBoundary(
                                child: WebViewWidget(
                                  key: ValueKey<String>(
                                    '${tab.id}_rev_${tab.renderRevision}',
                                  ),
                                  controller: tab.controller!,
                                ),
                              )
                            : const Center(
                                child: CircularProgressIndicator(),
                              )),
                  ),
                ],
              ),
            ),
            if (widget.isFullscreen && allowed)
              Positioned(
                top: 10,
                right: 10,
                child: Material(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(24),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (tab.canGoBack)
                        IconButton(
                          tooltip: 'ย้อนกลับ',
                          icon: const Icon(Icons.arrow_back_ios_new_rounded,
                              size: 16, color: Colors.white),
                          onPressed: () => tab.controller?.goBack(),
                        ),
                      IconButton(
                        tooltip: 'ออกจากเต็มจอ',
                        icon: const Icon(Icons.fullscreen_exit_rounded,
                            size: 20, color: Colors.white),
                        onPressed: widget.onToggleFullscreen,
                      ),
                    ],
                  ),
                ),
              ),
            if (!allowed)
              ValueListenableBuilder<DrivingTelemetry>(
                valueListenable: widget.drivingStateService.telemetry,
                builder: (_, DrivingTelemetry telemetry, __) =>
                    _buildSafetyShieldOverlay(telemetry),
              ),
          ],
        );
      },
    );
  }

  /// Matches the user's reference screenshot: crisp white iOS Browser home screen
  /// with large "Browser" header, top-right [☰ | tab-count] pill, soft search bar,
  /// "Recently Visited" row, and 4-column "Popular Sites" squircle icon grid!
  Widget _buildIosStyleBrowserHome(bool isDark, bool allowed) {
    final Color textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color pillBg =
        isDark ? const Color(0xFF151F33) : const Color(0xFFF2F2F7);
    final Color hintColor =
        isDark ? Colors.white38 : const Color(0xFF9CA3AF);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth >= 700 ? 6 : 4;

        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
          children: <Widget>[
            // Top Header: "Browser" + [ ☰ | tabCount ] pill
            Row(
              children: <Widget>[
                Text(
                  'Browser',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: textColor,
                  ),
                ),
                const Spacer(),
                Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints:
                            const BoxConstraints(minWidth: 36, minHeight: 36),
                        tooltip: 'ตั้งค่าโหมดขับขี่ / เปิด Safari',
                        icon: Icon(Icons.menu_rounded,
                            size: 20, color: textColor),
                        onPressed: () {
                          _showBrowserMenu(context);
                        },
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _openTabsSheet,
                        child: Container(
                          width: 24,
                          height: 24,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: textColor, width: 1.8),
                          ),
                          child: Text(
                            '${_tabs.length}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Soft Pill Search Bar ("Search or enter website")
            Container(
              height: 46,
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(23),
              ),
              child: TextField(
                controller: _urlController,
                enabled: allowed,
                textInputAction: TextInputAction.go,
                onSubmitted: (String value) => _navigateTo(value),
                style: TextStyle(fontSize: 15, color: textColor),
                decoration: InputDecoration(
                  hintText: 'Search or enter website',
                  hintStyle: TextStyle(color: hintColor, fontSize: 15),
                  prefixIcon: Icon(Icons.search_rounded, color: hintColor),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),

            // Recently Visited section
            if (_recentlyVisited.isNotEmpty) ...<Widget>[
              const SizedBox(height: 22),
              Text(
                'Recently Visited',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 96,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _recentlyVisited.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (BuildContext context, int i) {
                    final _VisitedSite visited = _recentlyVisited[i];
                    final _PopularSite? matched =
                        _findPopularSiteByUrl(visited.url);
                    return SizedBox(
                      width: 72,
                      child: _SiteIconTile(
                        title: visited.title,
                        isDark: isDark,
                        badge: matched != null
                            ? _buildBrandGlyph(matched)
                            : Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0284C7),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: const Icon(
                                  Icons.public_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                        onTap: () => _navigateTo(
                          visited.url,
                          friendlyTitle: visited.title,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],

            // Popular Sites 4-column grid
            const SizedBox(height: 18),
            Text(
              'Popular Sites',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            const SizedBox(height: 14),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _popularSites.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
                childAspectRatio: 0.78,
              ),
              itemBuilder: (BuildContext context, int i) {
                final _PopularSite site = _popularSites[i];
                return _SiteIconTile(
                  title: site.title,
                  isDark: isDark,
                  badge: _buildBrandGlyph(site),
                  onTap: () => _navigateTo(
                    site.url,
                    friendlyTitle: site.title,
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildBrandGlyph(_PopularSite site) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: site.bgColor,
        borderRadius: BorderRadius.circular(12),
        border: site.bgColor == const Color(0xFFFFFFFF)
            ? Border.all(color: const Color(0xFFE5E7EB))
            : null,
      ),
      child: site.icon != null
          ? Icon(site.icon, color: site.fgColor, size: 26)
          : Text(
              site.badgeText,
              maxLines: 1,
              style: TextStyle(
                color: site.fgColor,
                fontWeight: FontWeight.w900,
                fontSize: site.badgeText.length > 3 ? 10 : 18,
                letterSpacing: -0.4,
              ),
            ),
    );
  }

  Widget _buildWebActiveToolbar(_BrowserTab tab, bool allowed, bool isDark) {
    final Color barBg = isDark ? const Color(0xFF0A101F) : Colors.white;
    final Color borderColor =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE5E7EB);
    final Color inputBg =
        isDark ? const Color(0xFF131D31) : const Color(0xFFF2F2F7);
    final Color iconColor = isDark ? Colors.white : const Color(0xFF111827);

    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: barBg,
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Row(
        children: <Widget>[
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            tooltip: 'หน้าหลัก',
            icon: Icon(Icons.home_rounded, size: 20, color: iconColor),
            onPressed: () {
              setState(() {
                tab.showingHome = true;
                tab.needsExternalAuthHint = false;
                _urlController.clear();
              });
            },
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            tooltip: 'ย้อนกลับ',
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 17,
              color: iconColor,
            ),
            onPressed: () async {
              final bool canBack = await tab.controller?.canGoBack() ?? false;
              if (canBack) {
                await tab.controller?.goBack();
                final bool stillCanBack =
                    await tab.controller?.canGoBack() ?? false;
                if (mounted) {
                  setState(() => tab.canGoBack = stillCanBack);
                }
              } else if (mounted) {
                setState(() {
                  tab.showingHome = true;
                  tab.needsExternalAuthHint = false;
                  _urlController.clear();
                });
              }
            },
          ),
          Expanded(
            child: SizedBox(
              height: 36,
              child: TextField(
                controller: _urlController,
                enabled: allowed,
                textInputAction: TextInputAction.go,
                onSubmitted: (String value) => _navigateTo(value),
                style: TextStyle(fontSize: 13, color: iconColor),
                decoration: InputDecoration(
                  hintText: 'Search or enter website',
                  filled: true,
                  fillColor: inputBg,
                  contentPadding: const EdgeInsets.only(left: 12),
                  suffixIcon: IconButton(
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    tooltip: 'รีโหลดหน้าเว็บ',
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: iconColor.withValues(alpha: 0.78),
                    ),
                    onPressed: allowed ? _reloadActiveTab : null,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            tooltip: 'เปิดใน Safari / Chrome (สำหรับล็อกอิน Gmail / Google)',
            icon: const Icon(
              Icons.open_in_browser_rounded,
              size: 20,
              color: Color(0xFF0284C7),
            ),
            onPressed: () {
              final Uri uri = CarBrowserScreen.normalizeInputToUri(
                tab.url.isNotEmpty ? tab.url : _urlController.text,
              );
              _openInOfficialSafariOrChrome(uri);
            },
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _openTabsSheet,
            child: Container(
              width: 24,
              height: 24,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: iconColor, width: 1.6),
              ),
              child: Text(
                '${_tabs.length}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: iconColor,
                ),
              ),
            ),
          ),
          if (widget.onToggleFullscreen != null)
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              tooltip: 'เต็มจอ',
              icon: Icon(Icons.fullscreen_rounded, size: 20, color: iconColor),
              onPressed: widget.onToggleFullscreen,
            ),
        ],
      ),
    );
  }

  Widget _buildLoadErrorBanner(_BrowserTab tab) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      color: const Color(0xFFB45309),
      child: Row(
        children: <Widget>[
          const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 17),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'หน้าเว็บไม่ตอบสนอง (${tab.lastLoadError})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFFB45309),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: const Size(0, 30),
            ),
            onPressed: () => _recoverTab(tab),
            child: const Text(
              'โหลดใหม่',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoogleAuthSafariBanner(_BrowserTab tab) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: const Color(0xFF0284C7),
      child: Row(
        children: <Widget>[
          const Icon(Icons.lock_open_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Google บล็อกการล็อกอินใน WebView — แตะปุ่มด้านขวาเพื่อเปิดด้วย Safari / Chrome',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF0284C7),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: const Size(0, 32),
            ),
            onPressed: () {
              final Uri uri = CarBrowserScreen.normalizeInputToUri(
                tab.url.isNotEmpty ? tab.url : 'https://accounts.google.com',
              );
              _openInOfficialSafariOrChrome(uri);
            },
            child: const Text(
              'เปิด Safari',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showBrowserMenu(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: isDark ? const Color(0xFF11192B) : Colors.white,
      builder: (BuildContext ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.mail_rounded, color: Color(0xFFEA4335)),
                title: const Text('เปิด Gmail / ล็อกอิน Google ใน Safari'),
                subtitle: const Text(
                  'ใช้ Safari ในแอพ (SFSafariViewController) เพื่อผ่านการยืนยันตัวตนของ Google',
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openInOfficialSafariOrChrome(
                    Uri.parse('https://mail.google.com'),
                  );
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.play_circle_fill_rounded, color: Colors.red),
                title: const Text('เปิด YouTube (แบบล็อกอินได้) ใน Safari'),
                subtitle: const Text('ใช้บัญชี Google ที่ล็อกอินใน Safari ได้ทันที'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openInOfficialSafariOrChrome(
                    Uri.parse('https://m.youtube.com'),
                  );
                },
              ),
              if (widget.onOpenControlSheet != null)
                ListTile(
                  leading: const Icon(Icons.tune_rounded),
                  title: const Text('ตั้งค่าโหมดผู้ขับขี่ / ผู้โดยสาร'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    widget.onOpenControlSheet!();
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSafetyShieldOverlay(DrivingTelemetry telemetry) {
    return Container(
      color: const Color(0xF5070B14),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF11192B),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: Colors.orangeAccent.withValues(alpha: 0.55),
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.shield_rounded,
                size: 42,
                color: Colors.orangeAccent,
              ),
              const SizedBox(height: 10),
              const Text(
                'ล็อกเบราว์เซอร์อัตโนมัติขณะขับขี่',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'ความเร็ว ${telemetry.speedKmh.toStringAsFixed(0)} กม./ชม. '
                '(เกณฑ์ตัดภาพ ≥ ${telemetry.speedCutoffKmh.toStringAsFixed(0)} กม./ชม.)',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: widget.onSwitchToAudio,
                    icon: const Icon(Icons.radio_rounded, size: 18),
                    label: const Text('ไปที่วิทยุ'),
                  ),
                  if (widget.onOpenControlSheet != null)
                    OutlinedButton.icon(
                      onPressed: widget.onOpenControlSheet,
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('โหมด/ความเร็ว'),
                    ),
                  if (kDebugMode)
                    OutlinedButton(
                      onPressed: () =>
                          widget.drivingStateService.setDebugSpeedKmh(0),
                      child: const Text('หยุดรถ 0'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SiteIconTile extends StatelessWidget {
  const _SiteIconTile({
    required this.title,
    required this.badge,
    required this.isDark,
    required this.onTap,
  });

  final String title;
  final Widget badge;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 66,
            height: 66,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF151F33) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF26334D)
                    : const Color(0xFFEDEDEF),
              ),
              boxShadow: isDark
                  ? null
                  : <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
            ),
            child: badge,
          ),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : const Color(0xFF1F2937),
            ),
          ),
        ],
      ),
    );
  }
}
