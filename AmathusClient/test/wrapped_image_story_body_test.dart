import 'package:amathus/views/common/wrapped_image_story_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'WrappedImageStoryBody splits long narrative beside and underneath the image',
    (WidgetTester tester) async {
      const title = 'Elections Update';
      const narrative =
          'The Republican Turkish Party (CTP) achieved a historic result in '
          'the early general elections in north Cyprus, securing 25 seats and '
          'falling just one short of an absolute majority. Party leader Tufan '
          'Erhürman celebrated the shift in political will, while the National '
          'Unity Party (UBP) led by Ünal Üstel conceded defeat, stating they '
          'would serve as the main opposition.';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 480,
                child: WrappedImageStoryBody(
                  title: title,
                  titleStyle: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                  body: narrative,
                  bodyStyle: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                  ),
                  imageWidth: 124,
                  imageHeight: 92,
                  imageSpacing: 14,
                  image: ColoredBox(
                    key: Key('story-image'),
                    color: Colors.blue,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final textWidgets = tester
          .widgetList<Text>(find.descendant(
            of: find.byType(WrappedImageStoryBody),
            matching: find.byType(Text),
          ))
          .toList();

      // Title + top narrative beside image + bottom full-width narrative.
      expect(textWidgets.length, 3);
      expect(textWidgets[0].data, title);

      final combined = '${textWidgets[1].data!} ${textWidgets[2].data!}';
      expect(combined, narrative);

      final topRect = tester.getRect(find.text(textWidgets[1].data!));
      final bottomRect = tester.getRect(find.text(textWidgets[2].data!));
      final imageRect = tester.getRect(find.byKey(const Key('story-image')));

      // Top portion stays to the left of the image; bottom portion spans under it
      // without an extra vertical gap between the split lines.
      expect(topRect.right, lessThanOrEqualTo(imageRect.left));
      expect(bottomRect.top, greaterThanOrEqualTo(imageRect.bottom - 4.0));
      expect(bottomRect.top - topRect.bottom, lessThanOrEqualTo(4.0));
      expect(bottomRect.right, greaterThan(imageRect.left));
    },
  );

  testWidgets(
    'WrappedImageStoryBody puts full narrative underneath when title fills image height',
    (WidgetTester tester) async {
      const title =
          'CTP Secures Major Victory in North Cyprus Early Elections Across Regions';
      const narrative =
          'The Republican Turkish Party (CTP) achieved a historic result in '
          'the early general elections in north Cyprus, securing 25 seats.';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: WrappedImageStoryBody(
                  title: title,
                  titleStyle: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                  body: narrative,
                  bodyStyle: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                  ),
                  imageWidth: 124,
                  imageHeight: 92,
                  imageSpacing: 14,
                  image: ColoredBox(
                    key: Key('story-image'),
                    color: Colors.blue,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text(title), findsOneWidget);
      expect(find.text(narrative), findsOneWidget);

      final bodyRect = tester.getRect(find.text(narrative));
      final imageRect = tester.getRect(find.byKey(const Key('story-image')));
      expect(bodyRect.top, greaterThanOrEqualTo(imageRect.bottom));
      expect(bodyRect.right, greaterThan(imageRect.left));
    },
  );

  testWidgets(
    'WrappedImageStoryBody keeps short narrative in a single Text beside the image',
    (WidgetTester tester) async {
      const title = 'Short Title';
      const narrative = 'Brief summary.';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 480,
                child: WrappedImageStoryBody(
                  title: title,
                  titleStyle: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                  body: narrative,
                  bodyStyle: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                  ),
                  imageWidth: 124,
                  imageHeight: 92,
                  image: ColoredBox(
                    key: Key('story-image'),
                    color: Colors.blue,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text(title), findsOneWidget);
      expect(find.text(narrative), findsOneWidget);
    },
  );

  testWidgets(
    'WrappedImageStoryBody renders full-width when image is null',
    (WidgetTester tester) async {
      const title = 'No Image Story';
      const narrative = 'Full width narrative without thumbnail.';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 420,
                child: WrappedImageStoryBody(
                  title: title,
                  titleStyle: TextStyle(fontSize: 16.5, height: 1.35),
                  body: narrative,
                  bodyStyle: TextStyle(fontSize: 14, height: 1.45),
                  image: null,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text(title), findsOneWidget);
      expect(find.text(narrative), findsOneWidget);
    },
  );
}
