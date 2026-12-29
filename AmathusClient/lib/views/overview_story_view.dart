import 'package:amathus/controllers/feeditems_controller.dart';
import 'package:amathus/controllers/translate_controller.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/utils/url_sync.dart';
import 'package:amathus/views/common/feed_image.dart';
import 'package:amathus/views/common/offline_banner.dart';
import 'package:amathus/views/common/share_iconbutton.dart';
import 'package:amathus/views/common/source_language_filter_bar.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:amathus/views/feeditem_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;

void openOverviewSource(
  BuildContext context,
  OverviewStorySource source, {
  String? overrideTopic,
}) {
  final feed = source.toFeed();
  final cached = FeedItemsController.findCachedItemByUrl(
    source.article.url,
  );
  final useCached = cached != null &&
      (cached.feed == null ||
          cached.feed!.id.trim().toLowerCase() ==
              source.feedId.trim().toLowerCase());
  final feedItem = useCached ? cached : source.toFeedItem();
  feedItem.feed ??= feed;

  final activeOverviewLang =
      Constants.overviewTranslateLanguageNotifier.value;
  final sourceLang = Constants.resolveFeedLanguage(
    source.feedId,
    source.feedLanguage,
  );
  if (activeOverviewLang != null && activeOverviewLang != sourceLang) {
    TranslateController.activeLanguageNotifier(feedItem).value =
        activeOverviewLang;
  }

  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => FeedItemView(
        item: feedItem,
        overrideTopic: overrideTopic,
      ),
    ),
  );
}

class OverviewStoryView extends StatelessWidget {
  final OverviewStory story;
  final bool isColumnist;

  const OverviewStoryView({
    super.key,
    required this.story,
    this.isColumnist = false,
  });

  List<OverviewStorySource> _visibleSources() {
    final filtered = story.sources
        .where((s) => Constants.isFeedVisible(s.feedId))
        .toList();
    return filtered.isNotEmpty ? filtered : story.sources;
  }

  @override
  Widget build(BuildContext context) {
    return BrowserUrlScope(
      url: BrowserUrlSync.urlForOverviewStory(
        story,
        isColumnist: isColumnist,
      ),
      child: ListenableBuilder(
      listenable: Listenable.merge([
        Constants.languageNotifier,
        Constants.showOriginalNotifier,
        Constants.overviewTranslateLanguageNotifier,
        Constants.hiddenFeedsNotifier,
      ]),
      builder: (context, _) {
        final sources = _visibleSources();
        final sourceLang = story.majorityLanguage(sources);
        final activeTranslateLang =
            Constants.overviewTranslateLanguageNotifier.value;
        final effectiveLang = activeTranslateLang ?? sourceLang;
        final title = story.titleFor(effectiveLang);
        final narrative = story.narrativeFor(effectiveLang);
        final resolvedImage = Constants.resolveImageUrl(story.imageUrl);
        final time = timeago.format(
          story.publishDate,
          locale: Constants.currentLanguage,
        );
        final shareItem = FeedItem(
          title,
          story.publishDate,
          narrative,
          narrative,
          story.imageUrl,
          sources.isNotEmpty ? sources.first.article.url : null,
        );
        if (sources.isNotEmpty) {
          shareItem.feed = sources.first.toFeed();
        }

        return Scaffold(
          appBar: AppBar(
            centerTitle: true,
            titleSpacing: 4,
            title: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Transform.scale(
                        scale: 1.14,
                        child: Image.asset(
                          'assets/launcher/icon.png',
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      Constants.OVERVIEW,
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
            actions: const [
              Padding(
                padding: EdgeInsets.only(left: 8, right: 12),
                child: Center(
                  child: AppLanguageButton(lightOnDark: true),
                ),
              ),
            ],
          ),
          body: Column(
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
                                    TopicBadgePill(
                                      topicCode: story.effectiveTopic,
                                    ),
                                    const Spacer(),
                                    Icon(
                                      Icons.schedule_rounded,
                                      size: 13.5,
                                      color: Colors.blueGrey.shade500,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      time,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.blueGrey.shade600,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    ShareIconButton(
                                      item: shareItem,
                                      overviewStory: story,
                                      overviewSources: sources,
                                      isColumnist: isColumnist,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                    height: 1.32,
                                  ),
                                ),
                                if (resolvedImage.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 16),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxHeight: 280,
                                        ),
                                        child: SizedBox(
                                          width: double.infinity,
                                          child: kIsWeb
                                              ? Image.network(
                                                  resolvedImage,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (
                                                    context,
                                                    error,
                                                    stackTrace,
                                                  ) =>
                                                      const SizedBox.shrink(),
                                                )
                                              : CachedNetworkImage(
                                                  imageUrl: resolvedImage,
                                                  fit: BoxFit.cover,
                                                  memCacheWidth: 1080,
                                                  errorWidget: (
                                                    context,
                                                    url,
                                                    error,
                                                  ) =>
                                                      const SizedBox.shrink(),
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                if (narrative.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Text(
                                    narrative,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      height: 1.65,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                ],
                                if (sources.isNotEmpty) ...[
                                  const SizedBox(height: 20),
                                  const Divider(
                                    height: 1,
                                    color: Color(0xFFE2E8F0),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    Constants.COVERED_BY,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.blueGrey.shade600,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  for (var i = 0; i < sources.length; i++) ...[
                                    if (i > 0) const SizedBox(height: 8),
                                    _OverviewStorySourceTile(
                                      source: sources[i],
                                      overrideTopic: story.effectiveTopic,
                                    ),
                                  ],
                                ],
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
          ),
        );
      },
    ),
    );
  }
}

class _OverviewStorySourceTile extends StatelessWidget {
  final OverviewStorySource source;
  final String overrideTopic;

  const _OverviewStorySourceTile({
    required this.source,
    required this.overrideTopic,
  });

  @override
  Widget build(BuildContext context) {
    final feed = source.toFeed();
    final headline = source.article.title.trim();

    return Material(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openOverviewSource(
          context,
          source,
          overrideTopic: overrideTopic,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              FeedImage(
                item: feed,
                width: 64,
                height: 26,
                compact: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      source.feedTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.blueGrey.shade600,
                      ),
                    ),
                    if (headline.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        headline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                          height: 1.32,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: Colors.blueGrey.shade400,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
