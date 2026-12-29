import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/driving_state_service.dart';

class _QuickBookmark {
  const _QuickBookmark({
    required this.title,
    required this.subtitle,
    required this.url,
    required this.icon,
    required this.gradient,
  });

  final String title;
  final String subtitle;
  final String url;
  final IconData icon;
  final List<Color> gradient;
}

/// Car-optimized Browser with edge-to-edge Fullscreen Cinema mode,
/// sleek compact toolbar, large Quick Bookmarks, and Driver speed safety lockout.
class CarBrowserScreen extends StatefulWidget {
  const CarBrowserScreen({
    super.key,
    required this.drivingStateService,
    required this.onSwitchToAudio,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.onOpenControlSheet,
  });

  final DrivingStateService drivingStateService;
  final VoidCallback onSwitchToAudio;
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

  @override
  State<CarBrowserScreen> createState() => _CarBrowserScreenState();
}

class _CarBrowserScreenState extends State<CarBrowserScreen> {
  static const List<_QuickBookmark> _bookmarks = <_QuickBookmark>[
    _QuickBookmark(
      title: 'YouTube',
      subtitle: 'วิดีโอและมิวสิกวิดีโอ',
      url: 'https://m.youtube.com',
      icon: Icons.play_circle_filled_rounded,
      gradient: <Color>[Color(0xFFDC2626), Color(0xFFF97316)],
    ),
    _QuickBookmark(
      title: 'Google ค้นหา',
      subtitle: 'ค้นหาข้อมูลและสถานที่',
      url: 'https://www.google.com',
      icon: Icons.search_rounded,
      gradient: <Color>[Color(0xFF0284C7), Color(0xFF38BDF8)],
    ),
    _QuickBookmark(
      title: 'PlugShare EV',
      subtitle: 'แผนที่จุดชาร์จ EV',
      url: 'https://www.plugshare.com',
      icon: Icons.ev_station_rounded,
      gradient: <Color>[Color(0xFF059669), Color(0xFF34D399)],
    ),
    _QuickBookmark(
      title: 'ข่าว Thai PBS',
      subtitle: 'ข่าวสารและจราจร',
      url: 'https://www.thaipbs.or.th',
      icon: Icons.newspaper_rounded,
      gradient: <Color>[Color(0xFFD97706), Color(0xFFFBBF24)],
    ),
    _QuickBookmark(
      title: 'พยากรณ์อากาศ',
      subtitle: 'กรมอุตุนิยมวิทยา',
      url: 'https://www.tmd.go.th',
      icon: Icons.cloud_rounded,
      gradient: <Color>[Color(0xFF2563EB), Color(0xFF60A5FA)],
    ),
    _QuickBookmark(
      title: 'Wikipedia ไทย',
      subtitle: 'สารานุกรมความรู้',
      url: 'https://th.wikipedia.org',
      icon: Icons.menu_book_rounded,
      gradient: <Color>[Color(0xFF7C3AED), Color(0xFFA78BFA)],
    ),
  ];

  final TextEditingController _urlController = TextEditingController();
  WebViewController? _webController;

  bool _showingHome = true;
  bool _canGoBack = false;
  bool _canGoForward = false;
  int _loadingProgress = 0;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  WebViewController _ensureController() {
    if (_webController != null) {
      return _webController!;
    }
    final WebViewController controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF070B14))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (mounted) {
              setState(() => _loadingProgress = progress);
            }
          },
          onPageFinished: (String url) async {
            final bool back = await _webController?.canGoBack() ?? false;
            final bool fwd = await _webController?.canGoForward() ?? false;
            if (!mounted) {
              return;
            }
            setState(() {
              _urlController.text = url;
              _canGoBack = back;
              _canGoForward = fwd;
              _loadingProgress = 100;
            });
          },
        ),
      );
    _webController = controller;
    return controller;
  }

  Future<void> _navigateTo(String rawInput) async {
    final Uri target = CarBrowserScreen.normalizeInputToUri(rawInput);
    final WebViewController controller = _ensureController();
    setState(() {
      _showingHome = false;
      _loadingProgress = 10;
      _urlController.text = target.toString();
    });
    await controller.loadRequest(target);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DrivingTelemetry>(
      valueListenable: widget.drivingStateService.telemetry,
      builder: (BuildContext context, DrivingTelemetry telemetry, _) {
        final bool allowed = telemetry.shouldShowVideo;

        return Stack(
          children: <Widget>[
            Column(
              children: <Widget>[
                if (!widget.isFullscreen) _buildSlimToolbar(allowed),
                if (!_showingHome &&
                    _loadingProgress > 0 &&
                    _loadingProgress < 100)
                  LinearProgressIndicator(
                    value: _loadingProgress / 100.0,
                    minHeight: 2.5,
                    color: const Color(0xFF38BDF8),
                    backgroundColor: Colors.white10,
                  ),
                Expanded(
                  child: _showingHome
                      ? _buildQuickLaunchHome()
                      : (_webController != null
                          ? WebViewWidget(controller: _webController!)
                          : const SizedBox.shrink()),
                ),
              ],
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
                      if (_canGoBack)
                        IconButton(
                          tooltip: 'ย้อนกลับ',
                          icon: const Icon(Icons.arrow_back_ios_new_rounded,
                              size: 16, color: Colors.white),
                          onPressed: () => _webController?.goBack(),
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
            if (!allowed) _buildSafetyShieldOverlay(telemetry),
          ],
        );
      },
    );
  }

  Widget _buildSlimToolbar(bool allowed) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF0A101F),
        border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
      ),
      child: Row(
        children: <Widget>[
          _SlimBtn(
            icon: Icons.home_rounded,
            active: _showingHome,
            onPressed: () {
              setState(() {
                _showingHome = true;
                _urlController.clear();
              });
            },
          ),
          _SlimBtn(
            icon: Icons.arrow_back_ios_new_rounded,
            onPressed: (!_showingHome && _canGoBack)
                ? () => _webController?.goBack()
                : null,
          ),
          _SlimBtn(
            icon: Icons.arrow_forward_ios_rounded,
            onPressed: (!_showingHome && _canGoForward)
                ? () => _webController?.goForward()
                : null,
          ),
          _SlimBtn(
            icon: Icons.refresh_rounded,
            onPressed: !_showingHome ? () => _webController?.reload() : null,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SizedBox(
              height: 36,
              child: TextField(
                controller: _urlController,
                enabled: allowed,
                textInputAction: TextInputAction.go,
                onSubmitted: _navigateTo,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'พิมพ์ URL หรือค้นหา Google...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                  prefixIcon: const Icon(
                    Icons.public_rounded,
                    size: 16,
                    color: Color(0xFF38BDF8),
                  ),
                  suffixIcon: _urlController.text.isNotEmpty
                      ? IconButton(
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            _urlController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: const Color(0xFF131D31),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                ),
              ),
            ),
          ),
          if (!_showingHome && widget.onToggleFullscreen != null) ...<Widget>[
            const SizedBox(width: 4),
            _SlimBtn(
              icon: Icons.fullscreen_rounded,
              active: true,
              onPressed: widget.onToggleFullscreen,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickLaunchHome() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth >= 520 ? 3 : 2;
        return GridView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: _bookmarks.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: constraints.maxWidth >= 520 ? 1.85 : 1.5,
          ),
          itemBuilder: (BuildContext context, int index) {
            final _QuickBookmark item = _bookmarks[index];
            return InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _navigateTo(item.url),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[
                      const Color(0xFF11192B),
                      item.gradient.first.withValues(alpha: 0.14),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: item.gradient.first.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: item.gradient),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(item.icon, color: Colors.white, size: 22),
                    ),
                    const Spacer(),
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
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
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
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

class _SlimBtn extends StatelessWidget {
  const _SlimBtn({
    required this.icon,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      onPressed: onPressed,
      icon: Icon(
        icon,
        size: 18,
        color: active
            ? const Color(0xFF38BDF8)
            : (onPressed != null ? Colors.white : Colors.white24),
      ),
    );
  }
}
