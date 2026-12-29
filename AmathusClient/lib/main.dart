import 'dart:async';
import 'package:amathus/controllers/app_update_controller.dart';
import 'package:amathus/controllers/notifications_controller.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/utils/deep_link.dart';
import 'package:amathus/views/common/main_tabs_host.dart';
import 'package:amathus/views/feeditem_view.dart';
import 'package:amathus/views/overview_story_view.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;

final GlobalKey<ScaffoldMessengerState> _rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

typedef DeepLinkResolver = Future<FeedItem?> Function(DeepLinkTarget target);
typedef OverviewStoryResolver = Future<OverviewStory?> Function(
  DeepLinkTarget target,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  timeago.setLocaleMessages('tr', timeago.TrMessages());
  timeago.setLocaleMessages('el', timeago.GrMessages());
  timeago.setLocaleMessages('en', timeago.EnMessages());
  await Constants.initLanguage();
  NotificationsController.instance
      .attachScaffoldMessenger(_rootScaffoldMessengerKey);
  AppUpdateController.instance
      .attachScaffoldMessenger(_rootScaffoldMessengerKey);

  runApp(const AmathusApp());
  // Initialize Firebase & notification listeners after first frame is queued
  // so Android startup is never blocked waiting on Play Services/Firebase.
  unawaited(NotificationsController.instance.init());
}

class AmathusApp extends StatelessWidget {
  final Uri? initialUri;
  final DeepLinkResolver? deepLinkResolver;
  final OverviewStoryResolver? overviewStoryResolver;

  const AmathusApp({
    super.key,
    this.initialUri,
    this.deepLinkResolver,
    this.overviewStoryResolver,
  });

  @override
  Widget build(BuildContext context) {
    const primaryNavy = Color(0xFF0F2942);
    const surfaceBg = Color(0xFFF4F6F9);

    return ValueListenableBuilder<String>(
      valueListenable: Constants.languageNotifier,
      builder: (context, lang, _) {
        return MaterialApp(
          scaffoldMessengerKey: _rootScaffoldMessengerKey,
          title: Constants.APP_NAME,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: primaryNavy,
              primary: primaryNavy,
              secondary: Colors.amber.shade700,
              surface: Colors.white,
            ),
            scaffoldBackgroundColor: surfaceBg,
            appBarTheme: const AppBarTheme(
              backgroundColor: primaryNavy,
              foregroundColor: Colors.white,
              elevation: 0,
              centerTitle: true,
              titleTextStyle: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                letterSpacing: -0.2,
              ),
              iconTheme: IconThemeData(color: Colors.white),
            ),
          ),
          home: _DeepLinkHost(
            initialUri: initialUri ?? (kIsWeb ? Uri.base : null),
            resolver: deepLinkResolver ?? resolveArticleDeepLink,
            overviewStoryResolver:
                overviewStoryResolver ?? resolveOverviewStoryDeepLink,
          ),
        );
      },
    );
  }
}

class _DeepLinkHost extends StatefulWidget {
  final Uri? initialUri;
  final DeepLinkResolver resolver;
  final OverviewStoryResolver overviewStoryResolver;

  const _DeepLinkHost({
    required this.initialUri,
    required this.resolver,
    required this.overviewStoryResolver,
  });

  @override
  State<_DeepLinkHost> createState() => _DeepLinkHostState();
}

class _DeepLinkHostState extends State<_DeepLinkHost>
    with WidgetsBindingObserver {
  StreamSubscription<Uri>? _appLinksSub;
  String? _lastHandledUri;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppUpdateController.instance
        .attachScaffoldMessenger(_rootScaffoldMessengerKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(AppUpdateController.instance.checkOnLaunch());
      if (widget.initialUri != null) {
        _handleIncomingUri(widget.initialUri);
      } else if (!kIsWeb) {
        _initAppLinks();
      }
    });
  }

  void _initAppLinks() {
    final appLinks = AppLinks();
    appLinks.getInitialLink().then(_handleIncomingUri).catchError((_) {});
    _appLinksSub = appLinks.uriLinkStream.listen(
      _handleIncomingUri,
      onError: (_) {},
    );
  }

  void _handleIncomingUri(Uri? uri) {
    if (uri == null || !mounted) return;
    final raw = uri.toString();
    if (raw == _lastHandledUri) return;
    final target = parseArticleDeepLink(uri);
    if (target == null) return;
    _lastHandledUri = raw;
    unawaited(_openDeepLink(target));
  }

  @override
  void dispose() {
    _appLinksSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        AppUpdateController.instance.checkForDownloadedUpdateOnResume(),
      );
    }
  }

  Future<void> _openDeepLink(DeepLinkTarget target) async {
    if (!mounted) return;

    if (target.isOverviewStory) {
      final story = await widget.overviewStoryResolver(target);
      if (story != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => OverviewStoryView(
              story: story,
              isColumnist: target.isColumnist,
            ),
          ),
        );
        return;
      }
      if (target.itemUrl.isEmpty) return;
    }

    final item = await widget.resolver(target);
    if (item == null || !mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FeedItemView(item: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const MainTabsHost();
  }
}
