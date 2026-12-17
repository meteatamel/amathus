import 'package:flutter/material.dart';

/// Displays a story [title] and [body] alongside an optional top-right [image],
/// wrapping overflow lines of [body] at full width underneath [image] once the
/// text clears the image height.
class WrappedImageStoryBody extends StatelessWidget {
  final String title;
  final TextStyle titleStyle;
  final int? titleMaxLines;
  final TextOverflow? titleOverflow;

  final String body;
  final TextStyle bodyStyle;
  final int? bodyMaxLines;
  final TextOverflow? bodyOverflow;

  final Widget? image;
  final double imageWidth;
  final double imageHeight;
  final double imageSpacing;
  final double imageBottomSpacing;
  final double titleBodySpacing;

  const WrappedImageStoryBody({
    super.key,
    required this.title,
    required this.titleStyle,
    this.titleMaxLines,
    this.titleOverflow,
    required this.body,
    required this.bodyStyle,
    this.bodyMaxLines,
    this.bodyOverflow,
    this.image,
    this.imageWidth = 124,
    this.imageHeight = 86,
    this.imageSpacing = 14,
    this.imageBottomSpacing = 6,
    this.titleBodySpacing = 6,
  });

  Widget _buildTitleWidget() {
    return Text(
      title,
      maxLines: titleMaxLines,
      overflow: titleOverflow,
      style: titleStyle,
    );
  }

  Widget _buildBodyWidget(String text, {int? maxLines}) {
    final effectiveOverflow = maxLines != null
        ? (bodyOverflow ?? TextOverflow.ellipsis)
        : bodyOverflow;
    return Text(
      text,
      maxLines: maxLines,
      overflow: effectiveOverflow,
      style: bodyStyle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final imageWidget = image;
    if (imageWidget == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTitleWidget(),
          if (body.isNotEmpty) ...[
            SizedBox(height: titleBodySpacing),
            _buildBodyWidget(body, maxLines: bodyMaxLines),
          ],
        ],
      );
    }

    if (body.isEmpty) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _buildTitleWidget()),
          SizedBox(width: imageSpacing),
          SizedBox(
            width: imageWidth,
            height: imageHeight,
            child: imageWidget,
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final narrowWidth = maxWidth - imageWidth - imageSpacing;
        if (!maxWidth.isFinite || narrowWidth <= 40) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTitleWidget(),
                    SizedBox(height: titleBodySpacing),
                    _buildBodyWidget(body, maxLines: bodyMaxLines),
                  ],
                ),
              ),
              SizedBox(width: imageSpacing),
              SizedBox(
                width: imageWidth,
                height: imageHeight,
                child: imageWidget,
              ),
            ],
          );
        }

        final defaultStyle = DefaultTextStyle.of(context).style;
        final effectiveTitleStyle = defaultStyle.merge(titleStyle);
        final effectiveBodyStyle = defaultStyle.merge(bodyStyle);
        final textDirection = Directionality.of(context);
        final textScaler = MediaQuery.textScalerOf(context);

        final titlePainter = TextPainter(
          text: TextSpan(text: title, style: effectiveTitleStyle),
          textDirection: textDirection,
          textScaler: textScaler,
          maxLines: titleMaxLines,
          ellipsis: titleOverflow == TextOverflow.ellipsis ? '\u2026' : null,
        )..layout(maxWidth: narrowWidth);
        final titleHeight = titlePainter.height;
        titlePainter.dispose();

        final effectiveImageHeight = imageHeight + imageBottomSpacing;
        final remainingHeight =
            effectiveImageHeight - titleHeight - titleBodySpacing;

        // If the title alone already reaches (or nearly reaches) the bottom of
        // the image, place the entire body full-width underneath the header row.
        if (remainingHeight <= 4.0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildTitleWidget()),
                  SizedBox(width: imageSpacing),
                  SizedBox(
                    width: imageWidth,
                    height: imageHeight,
                    child: imageWidget,
                  ),
                ],
              ),
              SizedBox(height: titleBodySpacing),
              _buildBodyWidget(body, maxLines: bodyMaxLines),
            ],
          );
        }

        // Only lay out enough lines to find the split point beside the image.
        final estimatedLineHeight = (effectiveBodyStyle.fontSize ?? 14.0) *
            (effectiveBodyStyle.height ?? 1.2);
        final probeMaxLines = ((remainingHeight /
                        (estimatedLineHeight > 8.0 ? estimatedLineHeight : 8.0))
                    .ceil() +
                2)
            .clamp(2, 16);

        final bodyPainter = TextPainter(
          text: TextSpan(text: body, style: effectiveBodyStyle),
          textDirection: textDirection,
          textScaler: textScaler,
          maxLines: probeMaxLines,
        )..layout(maxWidth: narrowWidth);

        final int linesBeside;
        final bool allLinesFitBeside;
        int splitOffset = body.length;
        try {
          final lines = bodyPainter.computeLineMetrics();
          var beside = 0;
          double accumulatedHeight = 0;
          for (final line in lines) {
            if (accumulatedHeight >= remainingHeight - 4.0) {
              break;
            }
            accumulatedHeight += line.height;
            beside++;
          }
          linesBeside = beside;
          final truncatedByProbe = bodyPainter.didExceedMaxLines;
          allLinesFitBeside = (!truncatedByProbe && linesBeside >= lines.length) ||
              (bodyMaxLines != null && linesBeside >= bodyMaxLines!);

          if (!allLinesFitBeside && linesBeside < lines.length) {
            final splitLine = lines[linesBeside];
            final splitY =
                (splitLine.baseline - splitLine.ascent) + splitLine.height * 0.5;
            final startX = textDirection == TextDirection.rtl ? narrowWidth : 0.0;
            splitOffset = bodyPainter
                .getPositionForOffset(Offset(startX, splitY))
                .offset
                .clamp(0, body.length);
          }
        } finally {
          bodyPainter.dispose();
        }

        // Everything fits beside the image (or is capped by bodyMaxLines there).
        if (allLinesFitBeside) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTitleWidget(),
                    SizedBox(height: titleBodySpacing),
                    _buildBodyWidget(body, maxLines: bodyMaxLines),
                  ],
                ),
              ),
              SizedBox(width: imageSpacing),
              SizedBox(
                width: imageWidth,
                height: imageHeight,
                child: imageWidget,
              ),
            ],
          );
        }

        final topText = body.substring(0, splitOffset).trimRight();
        final bottomText = body.substring(splitOffset).trimLeft();

        if (bottomText.isEmpty) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTitleWidget(),
                    SizedBox(height: titleBodySpacing),
                    _buildBodyWidget(body, maxLines: bodyMaxLines),
                  ],
                ),
              ),
              SizedBox(width: imageSpacing),
              SizedBox(
                width: imageWidth,
                height: imageHeight,
                child: imageWidget,
              ),
            ],
          );
        }

        final remainingMaxLines =
            bodyMaxLines != null ? (bodyMaxLines! - linesBeside) : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTitleWidget(),
                      if (topText.isNotEmpty) ...[
                        SizedBox(height: titleBodySpacing),
                        Text(topText, style: bodyStyle),
                      ],
                    ],
                  ),
                ),
                SizedBox(width: imageSpacing),
                Padding(
                  padding: EdgeInsets.only(bottom: imageBottomSpacing),
                  child: SizedBox(
                    width: imageWidth,
                    height: imageHeight,
                    child: imageWidget,
                  ),
                ),
              ],
            ),
            if (topText.isEmpty) SizedBox(height: titleBodySpacing),
            _buildBodyWidget(bottomText, maxLines: remainingMaxLines),
          ],
        );
      },
    );
  }
}
