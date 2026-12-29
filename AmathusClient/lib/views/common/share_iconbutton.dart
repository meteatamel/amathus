import 'package:amathus/models/feeditem.dart';
import 'package:amathus/models/overview.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/utils/deep_link.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

class ShareIconButton extends StatelessWidget {
  final FeedItem item;
  final OverviewStory? overviewStory;
  final List<OverviewStorySource>? overviewSources;
  final bool isColumnist;
  final bool showLabel;
  final bool compact;

  const ShareIconButton({
    super.key,
    required this.item,
    this.overviewStory,
    this.overviewSources,
    this.isColumnist = false,
    this.showLabel = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (showLabel) {
      return Tooltip(
        message: Constants.SHARE,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () async => await _socialShare(context),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.share_outlined,
                  size: 16,
                  color: Color(0xFF2563EB),
                ),
                const SizedBox(width: 8),
                Text(
                  Constants.SHARE,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return IconButton(
      tooltip: Constants.SHARE,
      visualDensity: compact ? VisualDensity.compact : null,
      style: compact
          ? IconButton.styleFrom(
              backgroundColor: const Color(0xFFF1F5F9),
              foregroundColor: const Color(0xFF0F2942),
              padding: const EdgeInsets.all(6),
              minimumSize: const Size(30, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            )
          : null,
      icon: Icon(
        Icons.share_rounded,
        size: compact ? 16 : 20,
        color: compact ? const Color(0xFF0F2942) : const Color(0xFF2563EB),
      ),
      onPressed: () async => await _socialShare(context),
    );
  }

  Future<void> _socialShare(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final payload = overviewStory != null
        ? buildOverviewSharePayload(
            overviewStory!,
            title: item.title,
            isColumnist: isColumnist,
            sources: overviewSources,
          )
        : buildSharePayload(item);
    await SharePlus.instance.share(
      ShareParams(
        text: payload.text,
        subject: payload.subject.isNotEmpty ? payload.subject : null,
        sharePositionOrigin:
            box != null ? box.localToGlobal(Offset.zero) & box.size : null,
      ),
    );
  }
}
