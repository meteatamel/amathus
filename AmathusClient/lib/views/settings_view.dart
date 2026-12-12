import 'package:amathus/controllers/app_update_controller.dart';
import 'package:amathus/controllers/feeds_controller.dart';
import 'package:amathus/controllers/feeds_storage.dart';
import 'package:amathus/models/feed.dart';
import 'package:amathus/views/common/feed_image.dart';
import 'package:amathus/views/common/progress_indicator.dart';
import 'package:amathus/views/common/translate_iconbutton.dart';
import 'package:amathus/views/overview_view.dart';
import 'package:flutter/material.dart';
import 'package:amathus/utils/constants.dart' as Constants;

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  void _handleBack(BuildContext context) {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const OverviewView()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: Constants.languageNotifier,
      builder: (context, _, __) {
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(
              onPressed: () => _handleBack(context),
            ),
            centerTitle: true,
            titleSpacing: 4,
            title: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(Constants.SETTINGS),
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
          body: const _ReorderableFeedList(),
        );
      },
    );
  }
}

class _ReorderableFeedList extends StatefulWidget {
  const _ReorderableFeedList();

  @override
  State<_ReorderableFeedList> createState() => _ReorderableFeedListState();
}

class _ReorderableFeedListState extends State<_ReorderableFeedList> {
  final FeedsStorage _storage = FeedsStorage();
  final FeedsController _controller = FeedsController();
  List<Feed>? _items;

  @override
  void initState() {
    super.initState();
    _loadFeeds();
  }

  Future<void> _loadFeeds() async {
    var stored = await _storage.read();
    if (stored == null || stored.isEmpty) {
      stored = await _controller.readAll();
    }
    if (mounted) {
      setState(() {
        _items = stored ?? <Feed>[];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) {
      return const CenteredProgressIndicator();
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        Constants.hiddenFeedsNotifier,
        Constants.languageNotifier,
      ]),
      builder: (context, _) {
        final visibleCount =
            items.where((f) => Constants.isFeedVisible(f.id)).length;

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ReorderableListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              buildDefaultDragHandles: false,
              header: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (AppUpdateController.instance.isSupportedPlatform) ...[
                      const _AppUpdateCard(),
                      const SizedBox(height: 18),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F2942)
                                .withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(
                            Icons.newspaper_rounded,
                            size: 19,
                            color: Color(0xFF0F2942),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            Constants.REORDER_NEWS,
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$visibleCount / ${items.length}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F2942),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      Constants.REORDER_HINT,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Colors.blueGrey.shade600,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              onReorderItem: _onReorderItem,
              children: [
                for (var i = 0; i < items.length; i++)
                  _FeedCard(
                    key: ValueKey(items[i].id),
                    item: items[i],
                    index: i,
                    isVisible: Constants.isFeedVisible(items[i].id),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _onReorderItem(int oldIndex, int newIndex) {
    final items = _items;
    if (items == null) return;
    setState(() {
      final item = items.removeAt(oldIndex);
      items.insert(newIndex, item);
    });

    FeedsController.setCachedFeeds(items);
    _storage.write(items);
  }
}

class _AppUpdateCard extends StatelessWidget {
  const _AppUpdateCard();

  @override
  Widget build(BuildContext context) {
    final controller = AppUpdateController.instance;
    return ValueListenableBuilder<AppUpdateStatus>(
      valueListenable: controller.statusNotifier,
      builder: (context, status, _) {
        final isBusy = status == AppUpdateStatus.checking ||
            status == AppUpdateStatus.downloading;
        final isReady = status == AppUpdateStatus.downloaded;

        final String subtitle;
        switch (status) {
          case AppUpdateStatus.checking:
            subtitle = Constants.APP_UPDATE_CHECKING;
            break;
          case AppUpdateStatus.downloading:
            subtitle = Constants.APP_UPDATE_DOWNLOADING;
            break;
          case AppUpdateStatus.downloaded:
            subtitle = Constants.APP_UPDATE_READY_TITLE;
            break;
          case AppUpdateStatus.idle:
            subtitle = Constants.APP_UPDATE_CARD_SUBTITLE;
            break;
        }

        return Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: isReady
                  ? const Color(0xFF0F2942)
                  : const Color(0xFFE2E8F0),
              width: isReady ? 1.5 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F2942).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isReady
                        ? Icons.system_update_rounded
                        : Icons.update_rounded,
                    size: 20,
                    color: const Color(0xFF0F2942),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Constants.APP_UPDATE_SECTION_TITLE,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.blueGrey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (isBusy)
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Color(0xFF0F2942),
                    ),
                  )
                else if (isReady)
                  FilledButton(
                    onPressed: () => controller.completeUpdate(),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0F2942),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    child: Text(Constants.APP_UPDATE_RESTART_ACTION),
                  )
                else
                  OutlinedButton(
                    onPressed: () =>
                        controller.checkForUpdate(userInitiated: true),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0F2942),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    child: Text(Constants.APP_UPDATE_CHECK_BUTTON),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FeedCard extends StatelessWidget {
  final Feed item;
  final int index;
  final bool isVisible;

  const _FeedCard({
    super.key,
    required this.item,
    required this.index,
    required this.isVisible,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isVisible
                ? const Color(0xFFE2E8F0)
                : const Color(0xFFE2E8F0).withValues(alpha: 0.6),
            width: 1,
          ),
        ),
        color: isVisible ? Colors.white : const Color(0xFFF8FAFC),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: Opacity(
            opacity: isVisible ? 1.0 : 0.45,
            child: FeedImage(
              item: item,
              width: 84,
              height: 34,
              compact: true,
            ),
          ),
          title: Opacity(
            opacity: isVisible ? 1.0 : 0.5,
            child: Text(
              item.title,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
                decoration: isVisible ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  isVisible
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                  size: 21,
                  color: isVisible
                      ? const Color(0xFF0F2942)
                      : const Color(0xFF94A3B8),
                ),
                onPressed: () {
                  Constants.setFeedVisible(item.id, !isVisible);
                },
              ),
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.all(8.0),
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    size: 22,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
