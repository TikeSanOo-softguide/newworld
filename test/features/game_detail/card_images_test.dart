import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/card_images.dart';

void main() {
  test('ace and ten aliases use the image filename', () {
    expect(cardFaceToken('S1'), 'S1');
    expect(cardFaceToken('sa'), 'S1');
    expect(cardFaceToken('DT'), 'D10');
    expect(cardFaceToken('H10'), 'H10');
    expect(cardFaceToken('CJ'), 'CJ');
    expect(cardFaceAsset('SA'), 'assets/images/cards/S1.jpg');
    expect(cardFaceToken('ZZ'), isNull);
    expect(cardFaceToken(''), isNull);
    expect(cardBackAsset, 'assets/images/cards/back.jpg');
  });
}
