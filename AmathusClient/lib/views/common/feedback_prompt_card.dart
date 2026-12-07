import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/contact_view.dart';
import 'package:flutter/material.dart';

class FeedbackPromptCard extends StatelessWidget {
  final VoidCallback? onDismiss;

  const FeedbackPromptCard({
    super.key,
    this.onDismiss,
  });

  void _openContact(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ContactView(),
      ),
    );
  }

  Widget _buildCtaPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF0F2942),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            Constants.FEEDBACK_CARD_CTA,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.arrow_forward_rounded,
            size: 13.5,
            color: Colors.white,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: Constants.languageNotifier,
      builder: (context, _, __) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF99F6E4), width: 1),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFF0F9FF),
                Color(0xFFECFEFF),
                Color(0xFFECFDF5),
              ],
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openContact(context),
              child: Stack(
                children: [
                  Positioned(
                    right: -24,
                    bottom: -36,
                    child: IgnorePointer(
                      child: Container(
                        width: 116,
                        height: 116,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              const Color(0xFF14B8A6).withValues(alpha: 0.16),
                              const Color(0xFF14B8A6).withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 500;
                        return Row(
                          crossAxisAlignment: isWide
                              ? CrossAxisAlignment.center
                              : CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(11),
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF0D9488),
                                    Color(0xFF0284C7),
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0284C7)
                                        .withValues(alpha: 0.22),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.tips_and_updates_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    Constants.FEEDBACK_CARD_TITLE,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F2942),
                                      height: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    Constants.FEEDBACK_CARD_SUBTITLE,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.35,
                                      color: Colors.blueGrey.shade700,
                                    ),
                                  ),
                                  if (!isWide) ...[
                                    const SizedBox(height: 7),
                                    _buildCtaPill(),
                                  ],
                                ],
                              ),
                            ),
                            if (isWide) ...[
                              const SizedBox(width: 12),
                              _buildCtaPill(),
                            ],
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: MaterialLocalizations.of(context)
                                  .closeButtonTooltip,
                              padding: const EdgeInsets.all(4),
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: Color(0xFF64748B),
                              ),
                              onPressed: onDismiss ??
                                  Constants.dismissFeedbackPromptForSession,
                            ),
                          ],
                        );
                      },
                    ),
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
