import 'package:borrowsafe/features/listings/presentation/widgets/item_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ItemImage.decodeWidthFor', () {
    test('grid card on a 3x phone decodes well below the upload size', () {
      final px = ItemImage.decodeWidthFor(
        BoxConstraints.tight(const Size(170, 180)),
        3,
      );
      expect(px, 700); // 180 * 3 * 1.25 = 675 -> rounded up to 700
    });

    test('uses the longer side so landscape photos still cover the box', () {
      final px = ItemImage.decodeWidthFor(
        BoxConstraints.tight(const Size(100, 200)),
        2,
      );
      expect(px, 500);
    });

    test('no resize when the box is as large as the upload', () {
      expect(
        ItemImage.decodeWidthFor(
          BoxConstraints.tight(const Size(430, 430)),
          3,
        ),
        isNull,
      );
    });

    test('no resize when the size is unknown', () {
      expect(ItemImage.decodeWidthFor(const BoxConstraints(), 3), isNull);
    });
  });
}
