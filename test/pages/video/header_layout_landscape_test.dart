import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:PiliPlus/pages/video/widgets/header_layout.dart';

const ids = [
  'status',
  'shield',
  'comments',
  'danmaku',
  'settings',
  'pip',
  'more',
];
const titleKey = ValueKey('title');
const actionGroup = ValueKey('action-group');
const leadingKey = ValueKey('leading');

Widget makeHarness({
  required double width,
  required String? title,
  required bool inline,
  double scale = 1,
  bool subtitle = false,
}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: HeaderLayout(
              inlineActions: inline,
              leading: Row(
                key: leadingKey,
                mainAxisSize: MainAxisSize.min,
                children: const [
                  SizedBox(width: 44, height: 44),
                  SizedBox(width: 44, height: 44),
                ],
              ),
              title: title == null
                  ? null
                  : Text(
                      title,
                      key: titleKey,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
              subtitle: title != null && subtitle
                  ? const Text(
                      '100人正在看',
                      maxLines: 1,
                      style: TextStyle(fontSize: 11),
                    )
                  : null,
              actions: Wrap(
                key: actionGroup,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final id in ids)
                    SizedBox(
                      key: ValueKey(id),
                      width: id == 'status' ? 100 : 44,
                      height: 44,
                      child: Center(
                        child: IconButton(
                          onPressed: () {},
                          icon: const Icon(Icons.settings, size: 18),
                          tooltip: id,
                        ),
                      ),
                    ),
                ],
              ),
              subactions: const SizedBox(height: 44),
            ),
          ),
        ),
      ),
    ),
  ),
);
List<Rect> positions(WidgetTester t) =>
    ids.map((id) => t.getRect(find.byKey(ValueKey(id)))).toList();
Future<void> setup(WidgetTester t) async {
  t.view.physicalSize = const Size(1000, 700);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('title arrival and length do not move wide landscape actions', (
    t,
  ) async {
    await setup(t);
    await t.pumpWidget(makeHarness(width: 760, title: null, inline: true));
    final reference = positions(t);
    final lead = t.getTopLeft(find.byKey(leadingKey));
    for (final title in ['短标题', '很长的标题' * 30]) {
      await t.pumpWidget(makeHarness(width: 760, title: title, inline: true));
      expect(positions(t), reference);
      expect(t.getTopLeft(find.byKey(leadingKey)), lead);
      expect(
        t.getRect(find.byKey(titleKey)).right,
        lessThanOrEqualTo(reference.first.left),
      );
      expect(t.takeException(), isNull);
    }
  });
  testWidgets('large text and metadata keep navigation and actions anchored', (
    t,
  ) async {
    await setup(t);
    await t.pumpWidget(
      makeHarness(width: 760, title: null, inline: true, scale: 2),
    );
    final reference = positions(t);
    final lead = t.getTopLeft(find.byKey(leadingKey));
    await t.pumpWidget(
      makeHarness(
        width: 760,
        title: '测试长标题' * 40,
        inline: true,
        scale: 2,
        subtitle: true,
      ),
    );
    expect(positions(t), reference);
    expect(t.getTopLeft(find.byKey(leadingKey)), lead);
    expect(t.takeException(), isNull);
  });
  testWidgets('narrow width wraps actions only when controls need more space', (
    t,
  ) async {
    await setup(t);
    await t.pumpWidget(makeHarness(width: 420, title: null, inline: true));
    final reference = positions(t);
    await t.pumpWidget(
      makeHarness(width: 420, title: '长标题' * 50, inline: true),
    );
    expect(positions(t), reference);
    expect(t.takeException(), isNull);
  });
  testWidgets('portrait title remains in separate row', (t) async {
    await setup(t);
    await t.pumpWidget(
      makeHarness(width: 393, title: '长标题' * 25, inline: false, subtitle: true),
    );
    expect(
      positions(t).first.top,
      greaterThanOrEqualTo(t.getRect(find.byKey(titleKey)).bottom),
    );
    expect(t.takeException(), isNull);
  });
}
