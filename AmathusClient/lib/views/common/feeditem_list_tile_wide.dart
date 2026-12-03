import 'package:amathus/controllers/translate_controller.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/feed_image.dart';
import 'package:amathus/views/common/share_iconbutton.dart';
import 'package:amathus/views/common/source_language_filter_bar.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:amathus/views/feeditem_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;

class FeedItemListTileWide extends StatelessWidget {
  final FeedItem item;

  const FeedItemListTileWide({super.key, required this.item});

  void _openItem(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FeedItemView(item: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolvedImage = Constants.resolveImageUrl(item.imageUrl);
    final time = timeago.format(
      item.publishDate,
      locale: Constants.currentLanguage,
    );
    final sourceLang = Constants.resolveFeedLanguage(
      item.feed?.id,
      item.feed?.language,
    );

    return ValueListenableBuilder<String?>(
      valueListenable: TranslateController.activeLanguageNotifier(item),
      builder: (context, activeLang, _) {
        final translated = activeLang != null
            ? TranslateController.getCached(item, activeLang)
            : null;
        final displayTitle =
            (translated != null && translated.title.trim().isNotEmpty)
                ? translated.title
                : item.title;
        final rawSummary = (item.summary ?? '').trim();
        final summary =
            (translated != null && translated.summary.trim().isNotEmpty)
                ? translated.summary.trim()
                : rawSummary;
        final rawAuthor = (item.author ?? '').trim();

        return Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFE2E8F0), width: 1),
          ),
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openItem(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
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
                                  topicCode: item.effectiveTopic,
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: Colors.blueGrey.shade500,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.blueGrey.shade600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                                height: 1.35,
                              ),
                            ),
                            if (summary.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                summary,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.blueGrey.shade700,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (resolvedImage.isNotEmpty) ...[
                        const SizedBox(width: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 124,
                            height: 92,
                            child: kIsWeb
                                ? Image.network(
                                    resolvedImage,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            const SizedBox.shrink(),
                                  )
                                : CachedNetworkImage(
                                    imageUrl: resolvedImage,
                                    fit: BoxFit.cover,
                                    errorWidget: (context, url, error) =>
                                        const SizedBox.shrink(),
                                  ),
                          ),
                        ),
                      ],
                    ],
                  ),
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
                              onTap: () => _openItem(context),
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
                      if (!item.isColumnist && rawAuthor.isNotEmpty)
                        Expanded(
                          child: Text(
                            rawAuthor,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.blueGrey.shade600,
                            ),
                          ),
                        )
                      else
                        const Spacer(),
                      ValueListenableBuilder<bool>(
                        valueListenable:
                            TranslateController.loadingNotifier(item),
                        builder: (context, isLoading, _) {
                          if (isLoading) {
                            return const Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF0F2942),
                                ),
                              ),
                            );
                          }
                          if (activeLang == null) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: SourceAndTranslationBadges(
                              sourceLang: sourceLang,
                              activeTranslationLang: activeLang,
                              compact: true,
                            ),
                          );
                        },
                      ),
                      ShareIconButton(item: item, compact: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
