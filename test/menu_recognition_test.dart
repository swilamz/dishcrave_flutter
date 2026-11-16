import 'package:dishcrave_flutter/menu_recognition.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _line(String text, double y, {double x = .1}) => {
  'text': text,
  'x': x,
  'y': y,
  'height': .03,
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('recognizes real English, separated prices and Arabic digits without sample dishes', () {
    final items = parseMenuLines([
      _line('Flat white 120.50 EGP', .9),
      _line('كباب ٢٥٠', .8),
      _line('Tea', .7),
      _line('40', .7, x: .8),
      _line('٦٥ قهوة', .6),
    ]);
    expect(items.map((v) => v.name), ['Flat white', 'كباب', 'Tea', 'قهوة']);
    expect(items.map((v) => v.priceCents), [12050, 25000, 4000, 6500]);
    expect(items.map((v) => v.id).toSet().length, 4);
  });
  test('ignores ambiguous size prices, foreign currencies, headings and duplicate text', () {
    final items = parseMenuLines([
      _line('Coffee 40 50 60', .9),
      _line(r'Tea $ 5', .8),
      _line('Menu', .7),
      _line('Espresso 40 Cappuccino 50', .6),
      _line('Tea 40', .5),
      _line('Tea 40', .4),
    ]);
    expect(items.map((v) => v.name), ['Tea']);
    expect(items.single.priceCents, 4000);
  });
  test('native channel receives only the selected local image path', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(DeviceMenuRecognizer.channel, (
      call,
    ) async {
      expect(call.method, 'recognize');
      expect(call.arguments, {'path': '/tmp/menu.jpg'});
      return [_line('Coffee 65', .8)];
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        DeviceMenuRecognizer.channel,
        null,
      ),
    );
    expect(
      (await const DeviceMenuRecognizer().recognize('/tmp/menu.jpg'))
          .single
          .name,
      'Coffee',
    );
  });
}
