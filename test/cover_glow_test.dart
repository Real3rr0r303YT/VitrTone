import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitrtone/models.dart';
import 'package:vitrtone/ui/glass.dart';

void main() {
  testWidgets('the cover glow loads the cover, blurs it and fills the screen', (tester) async {
    final file = File('${Directory.systemTemp.createTempSync().path}/cover.png');
    await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawColor(Colors.red, BlendMode.src);
      final img = await rec.endRecording().toImage(200, 200);
      await file.writeAsBytes((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
    await tester.pumpWidget(Stack(
      fit: StackFit.expand,
      textDirection: TextDirection.ltr,
      children: [
        AnimatedSwitcher(
          duration: Duration.zero,
          child: CoverGlow(track: Track(id: 't', title: 'T', art: file.path)),
        ),
      ],
    ));
    for (var i = 0; i < 20 && find.byType(RawImage).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    final raw = tester.widget<RawImage>(find.byType(RawImage));
    expect(raw.image!.width, 64);
    final pixel = await tester.runAsync(() => raw.image!.toByteData());
    expect(pixel!.getUint8(32 * 64 * 4 + 32 * 4), greaterThan(200)); // still red after the blur
    expect(tester.getSize(find.byType(RawImage)), tester.view.physicalSize / tester.view.devicePixelRatio);
  });
}
