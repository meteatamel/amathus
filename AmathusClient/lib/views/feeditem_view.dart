import 'package:amathus/controllers/translate_controller.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/views/common/feed_image.dart';
import 'package:amathus/views/common/offline_banner.dart';
import 'package:amathus/views/common/share_iconbutton.dart';
import 'package:amathus/views/common/source_language_filter_bar.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/utils/url_sync.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:url_launcher/url_launcher.dart';

class FeedItemView extends StatefulWidget {
  final FeedItem item;
  final String? overrideTopic;

  const FeedItemView({
    super.key,
    required this.item,
    this.overrideTopic,
  });

  @override
  State<FeedItemView> createState() => _FeedItemViewState();
}

class _FeedItemViewState extends State<FeedItemView> {
  FeedItem get item => widget.item;
  late String _syncedUrl;

  @override
  void initState() {
    super.initState();
    _syncedUrl = BrowserUrlSync.urlForFeedItem(item);
    BrowserUrlSync.push(_syncedUrl);
    Constants.languageNotifier.addListener(_syncTranslationWithAppLanguage);
    Constants.showOriginalNotifier.addListener(_syncTranslationWithAppLanguage);
    _syncTranslationWithAppLanguage();
  }

  @override
  void dispose() {
    BrowserUrlSync.pop(_syncedUrl);
    Constants.languageNotifier.removeListener(_syncTranslationWithAppLanguage);
    Constants.showOriginalNotifier
        .removeListener(_syncTranslationWithAppLanguage);
    super.dispose();
  }

  void _syncTranslationWithAppLanguage() {
    final targetLang = Constants.effectiveTranslateLanguage;
    if (targetLang == null) {
      TranslateController.clearTranslation(item);
      return;
    }
    TranslateController.translateItem(
      item,
      targetLang,
      includeDetail: true,
    );
  }

  void _openNewspaperFromDetail(BuildContext context) {
    final feedId = item.feed?.id;
    if (feedId == null || feedId.trim().isEmpty) return;
    Constants.selectNewspaperFilter(
      feedId,
      isColumnist: item.isColumnist,
    );
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sourceLang = Constants.resolveFeedLanguage(
      item.feed?.id,
      item.feed?.language,
    );
    final sourceTitle = item.feed?.title ?? '';
    final rawAuthor = (item.author ?? '').trim();
    final time = timeago.format(
      item.publishDate,
      locale: Constants.currentLanguage,
    );
    final bottomLabel = <String>[
      if (rawAuthor.isNotEmpty) rawAuthor,
      if (sourceTitle.isNotEmpty) sourceTitle,
      time,
    ].join(' • ');

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: item.feed != null
              ? Tooltip(
                  message: item.feed!.title,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _openNewspaperFromDetail(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FeedImage(
                            item: item.feed,
                            width: 88,
                            height: 32,
                            compact: true,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              item.feed!.title,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Text(Constants.APP_NAME),
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(left: 8, right: 12),
            child: Center(
              child: TranslateIconButton(
                item: item,
                includeDetail: true,
                lightOnDark: true,
              ),
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          TranslateController.activeLanguageNotifier(item),
          TranslateController.loadingNotifier(item),
          Constants.languageNotifier,
        ]),
        builder: (context, _) {
          final activeLang =
              TranslateController.activeLanguageNotifier(item).value;
          final isLoading = TranslateController.loadingNotifier(item).value;
          final translated = activeLang != null
              ? TranslateController.getCached(item, activeLang)
              : null;
          final displayTitle =
              (translated != null && translated.title.trim().isNotEmpty)
                  ? translated.title
                  : item.title;

          return Column(
            children: [
              const OfflineBanner(),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      children: [
                  Card(
                    elevation: 0,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: const BorderSide(
                        color: Color(0xFFE2E8F0),
                        width: 1,
                      ),
                    ),
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: item.isColumnist
                                      ? ColumnistBadgePill(author: rawAuthor)
                                      : TopicBadgePill(
                                          topicCode: widget.overrideTopic ??
                                              item.effectiveTopic,
                                        ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            displayTitle,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                              height: 1.32,
                            ),
                          ),
                          _buildItemImage(),
                          const SizedBox(height: 16),
                          _buildItemDetail(translated),
                          const SizedBox(height: 18),
                          const Divider(height: 1, color: Color(0xFFE2E8F0)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (item.feed != null) ...[
                                Tooltip(
                                  message: item.feed!.title,
                                  child: Material(
                                    color: Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () =>
                                          _openNewspaperFromDetail(context),
                                      child: FeedImage(
                                        item: item.feed,
                                        width: 72,
                                        height: 28,
                                        compact: true,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: Text(
                                  bottomLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.blueGrey.shade600,
                                  ),
                                ),
                              ),
                              if (isLoading)
                                const Padding(
                                  padding: EdgeInsets.only(left: 8, right: 4),
                                  child: SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF0F2942),
                                    ),
                                  ),
                                )
                              else if (activeLang != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8, right: 4),
                                  child: SourceAndTranslationBadges(
                                    sourceLang: sourceLang,
                                    activeTranslationLang: activeLang,
                                    compact: true,
                                  ),
                                ),
                              ShareIconButton(item: item),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildMoreButton(context),
                        ],
                      ),
                    ),
                  ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildItemImage() {
    final resolvedImage = Constants.resolveImageUrl(item.imageUrl);
    if (resolvedImage.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SizedBox(
            width: double.infinity,
            child: kIsWeb
                ? Image.network(
                    resolvedImage,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox.shrink(),
                  )
                : CachedNetworkImage(
                    imageUrl: resolvedImage,
                    fit: BoxFit.cover,
                    memCacheWidth: 1080,
                    errorWidget: (context, url, error) =>
                        const SizedBox.shrink(),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildItemDetail(TranslatedFeedItemContent? translated) {
    final rawDetail = (item.detail ?? '').trim();
    final detail = (translated != null && translated.detail.trim().isNotEmpty)
        ? translated.detail.trim()
        : rawDetail;
    if (detail.isNotEmpty) {
      return HtmlWidget(
        detail,
        textStyle: const TextStyle(
          fontSize: 16,
          height: 1.65,
          color: Color(0xFF1E293B),
        ),
        onTapUrl: (url) async {
          await _launchURL(url);
          return true;
        },
      );
    }

    final rawSummary = (item.summary ?? '').trim();
    final summary = (translated != null && translated.summary.trim().isNotEmpty)
        ? translated.summary.trim()
        : rawSummary;
    if (summary.isEmpty) {
      return const SizedBox.shrink();
    }

    return Text(
      summary,
      style: const TextStyle(
        fontSize: 16,
        height: 1.65,
        color: Color(0xFF1E293B),
      ),
    );
  }

  Widget _buildMoreButton(BuildContext context) {
    final url = item.url ?? '';
    if (url.isEmpty) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF0F2942),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: () async => await _launchURL(url),
        icon: const Icon(Icons.open_in_new_rounded, size: 18),
        label: Text(
          Constants.MORE,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _launchURL(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
