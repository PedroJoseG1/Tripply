import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/theme/tripply_theme.dart';
import 'package:tripply/wrapped/animation/social_share_service.dart';
import 'package:tripply/wrapped/animation/wrapped_share_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('tripply/social_share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Available social targets come from the platform channel', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'availableTargets');
      return {'instagram': true, 'tiktok': false};
    });
    const service = MethodChannelSocialShareService(channel: channel);
    final targets = await service.availableTargets();
    expect(targets[SocialTarget.instagram], isTrue);
    expect(targets[SocialTarget.tiktok], isFalse);
  });

  test(
    'Unavailable social channel falls back to false without throwing',
    () async {
      const service = MethodChannelSocialShareService(channel: channel);
      final targets = await service.availableTargets();
      expect(targets.values.every((value) => value == false), isTrue);
      expect(
        await service.shareTo(SocialTarget.instagram, '/tmp/a.mp4'),
        isFalse,
      );
    },
  );

  test('Direct share forwards target and path', () async {
    MethodCall? received;
    messenger.setMockMethodCallHandler(channel, (call) async {
      received = call;
      return true;
    });
    const service = MethodChannelSocialShareService(channel: channel);
    final shared = await service.shareTo(SocialTarget.tiktok, '/videos/a.mp4');
    expect(shared, isTrue);
    expect(received?.method, 'shareTo');
    final args = received?.arguments as Map<Object?, Object?>;
    expect(args['target'], 'tiktok');
    expect(args['path'], '/videos/a.mp4');
  });

  testWidgets('Share sheet shows installed apps and generic fallback', (
    tester,
  ) async {
    ShareSheetChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                choice = await showModalBottomSheet<ShareSheetChoice>(
                  context: context,
                  builder: (_) => const WrappedShareSheet(
                    available: {SocialTarget.instagram},
                  ),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('share-instagram')), findsOneWidget);
    expect(find.byKey(const ValueKey('share-tiktok')), findsNothing);
    expect(find.byKey(const ValueKey('share-more')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('share-instagram')));
    await tester.pumpAndSettle();
    expect(choice, ShareSheetChoice.instagram);
  });

  testWidgets('Share sheet can return the generic option', (tester) async {
    ShareSheetChoice? choice = ShareSheetChoice.more;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                choice = await showModalBottomSheet<ShareSheetChoice>(
                  context: context,
                  builder: (_) => const WrappedShareSheet(
                    available: {SocialTarget.instagram, SocialTarget.tiktok},
                  ),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('share-tiktok')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('share-more')));
    await tester.pumpAndSettle();
    expect(choice, ShareSheetChoice.more);
  });
}
