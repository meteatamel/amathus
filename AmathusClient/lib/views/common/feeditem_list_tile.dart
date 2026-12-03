import 'package:amathus/controllers/translate_controller.dart';
import 'package:amathus/models/feeditem.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/common/feed_image.dart';
import 'package:amathus/views/common/share_iconbutton.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:amathus/views/feeditem_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;

class FeedItemListTile extends StatelessWidget {
  final FeedItem item;

  const FeedItemListTile({super.key, required this.item});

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

        return Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFE2E8F0), width: 1),
          ),
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openItem(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Spacer(),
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
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayTitle,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                                height: 1.35,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (summary.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                summary,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: Colors.blueGrey.shade600,
                                  height: 1.4,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (resolvedImage.isNotEmpty) ...[
                        const SizedBox(width: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 96,
                            height: 76,
                            child: kIsWeb
                                ? Image.network(
                                    resolvedImage,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            Container(
                                      color: const Color(0xFFF1F5F9),
                                      child: Icon(
                                        Icons.article_outlined,
                                        color: Colors.blueGrey.shade300,
                                        size: 24,
                                      ),
                                    ),
                                  )
                                : CachedNetworkImage(
                                    imageUrl: resolvedImage,
                                    fit: BoxFit.cover,
                                    errorWidget: (context, url, error) =>
                                        Container(
                                      color: const Color(0xFFF1F5F9),
                                      child: Icon(
                                        Icons.article_outlined,
                                        color: Colors.blueGrey.shade300,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (item.feed != null)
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
                                width: 68,
                                height: 26,
                                compact: true,
                              ),
                            ),
                          ),
                        ),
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
                          if (activeLang == null || activeLang == sourceLang) {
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
