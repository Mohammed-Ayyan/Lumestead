import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/design_system/components/lumestead_cards.dart';
import 'package:lumestead/features/library/library_screen.dart';
import 'package:lumestead/features/uploads/upload_queue_controller.dart';
import 'package:lumestead/features/viewer/viewer_screen.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';
import '../support/fake_video_player_engine.dart';

class _FixedClientIdNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23liTestRo';
}

class _FixedMgmtClientIdNotifier extends ManagementClientIdNotifier {
  @override
  String build() => 'Iv23liTestMgmt';
}

class _AuthenticatedManagementAuthController extends ManagementAuthController {
  @override
  AuthState build() => const AuthState(
    status: AuthStatus.authenticated,
    accountLogin: 'desktop-tester',
  );

  @override
  Future<void> restoreNativeSession() async {}

  @override
  Future<String?> getAccessToken() async => 'test-mgmt-token';

  @override
  Future<void> disconnect() async {
    state = const AuthState.unauthenticated();
  }
}

void main() {
  Future<void> pumpDesktopApp(
    WidgetTester tester, {
    FakeStorageProvider? storage,
  }) async {
    const size = Size(1280, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: size),
        child: ProviderScope(
          overrides: [
            localDatabaseProvider.overrideWith((ref) {
              final db = LumesteadLocalDatabase(NativeDatabase.memory());
              ref.onDispose(db.close);
              return db;
            }),
            storageProvider.overrideWithValue(
              storage ?? FakeStorageProvider(readOnlyPreview: false),
            ),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(),
            ),
            authControllerProvider.overrideWith(FakeAuthController.new),
            githubClientIdProvider.overrideWith(_FixedClientIdNotifier.new),
            managementClientIdProvider.overrideWith(
              _FixedMgmtClientIdNotifier.new,
            ),
            onboardingCompletedProvider.overrideWith(
              () => OnboardingCompletedNotifier(true),
            ),
            managementAuthControllerProvider.overrideWith(
              _AuthenticatedManagementAuthController.new,
            ),
          ],
          child: const LumesteadApp(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Desktop Tab navigation, slash focus search, Esc clears selection, and DropTarget queues files',
    (tester) async {
      await pumpDesktopApp(tester);
      expect(find.byType(LibraryScreen), findsOneWidget);

      // Tab key moves focus cleanly without exceptions
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Press '/' to focus the search box
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pump();
      final searchEditable = tester.widget<EditableText>(
        find.byType(EditableText).first,
      );
      expect(searchEditable.focusNode.hasFocus, isTrue);

      // Select an item, then press Escape to clear selection
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryScreen)),
      );
      final firstId = container
          .read(libraryControllerProvider)
          .value!
          .items
          .first
          .id;
      container.read(selectedMediaIdsProvider.notifier).toggle(firstId);
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(container.read(selectedMediaIdsProvider), isEmpty);

      // Simulate drag-hover & drop onto DropTarget
      final dropTarget = tester.widget<DropTarget>(find.byType(DropTarget));
      dropTarget.onDragEntered?.call(
        DropEventDetails(
          localPosition: const Offset(200, 200),
          globalPosition: const Offset(200, 200),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Drop photos or videos'), findsOneWidget);

      final sampleJpeg = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR chunk
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, // IDAT chunk
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, // IEND chunk
        0x42, 0x60, 0x82,
      ]);
      final tmpDir = Directory.systemTemp.createTempSync('lumestead_dnd_');
      addTearDown(() {
        try {
          if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
        } catch (_) {}
      });
      final dropFile = File(
        '${tmpDir.path}${Platform.pathSeparator}dropped_sunset.png',
      )..writeAsBytesSync(sampleJpeg);

      dropTarget.onDragDone?.call(
        DropDoneDetails(
          files: [DropItemFile(dropFile.path)],
          localPosition: const Offset(200, 200),
          globalPosition: const Offset(200, 200),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        if (find.text('Upload photos & videos').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
      expect(find.text('Upload photos & videos'), findsOneWidget);
      final queueState = container.read(uploadQueueControllerProvider);
      expect(queueState.items, isNotEmpty);
      expect(
        queueState.items.any((i) => i.fileName == 'dropped_sunset.png'),
        isTrue,
      );
      expect(find.textContaining('dropped_sunset.png'), findsOneWidget);
    },
  );

  testWidgets(
    'Desktop right-click context menu & Viewer keyboard shortcuts (arrows, I, F, Esc)',
    (tester) async {
      await pumpDesktopApp(tester);
      final tile = find.byType(LumesteadMediaTile).first;
      expect(tile, findsOneWidget);

      // Secondary click opens desktop context menu
      await tester.tap(tile, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('Open in Viewer'), findsOneWidget);

      await tester.tap(find.text('Open in Viewer'));
      await tester.pumpAndSettle();
      expect(find.byType(ViewerScreen), findsOneWidget);

      // ArrowRight advances item counter
      expect(find.textContaining('1 / '), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.textContaining('2 / '), findsOneWidget);

      // ArrowLeft returns to item 1
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.textContaining('1 / '), findsOneWidget);

      // 'F' toggles favourite without error
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 'I' opens inspector
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
      await tester.pumpAndSettle();
      expect(find.text('File & Repository'), findsOneWidget);

      // Esc closes viewer back to library
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen), findsOneWidget);
    },
  );
}
