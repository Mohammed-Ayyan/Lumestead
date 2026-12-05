import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/features/library/library_screen.dart';

import '../test/support/fake_auth_controller.dart';
import '../test/support/fake_storage_provider.dart';
import '../test/support/fake_video_player_engine.dart';

final class _Rect extends Struct {
  @Int32()
  external int left;
  @Int32()
  external int top;
  @Int32()
  external int right;
  @Int32()
  external int bottom;
}

typedef _FindWindowNative = IntPtr Function(Pointer<Uint16>, Pointer<Uint16>);
typedef _FindWindowDart = int Function(Pointer<Uint16>, Pointer<Uint16>);

typedef _MoveWindowNative = Int32 Function(
  IntPtr,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
);
typedef _MoveWindowDart = int Function(int, int, int, int, int, int);

typedef _GetWindowRectNative = Int32 Function(IntPtr, Pointer<_Rect>);
typedef _GetWindowRectDart = int Function(int, Pointer<_Rect>);

typedef _GetClientRectNative = Int32 Function(IntPtr, Pointer<_Rect>);
typedef _GetClientRectDart = int Function(int, Pointer<_Rect>);

typedef _GetDpiForWindowNative = Uint32 Function(IntPtr);
typedef _GetDpiForWindowDart = int Function(int);

typedef _MallocNative = Pointer<Uint8> Function(IntPtr);
typedef _MallocDart = Pointer<Uint8> Function(int);
typedef _FreeNative = Void Function(Pointer<Uint8>);
typedef _FreeDart = void Function(Pointer<Uint8>);

class _Win32Bridge {
  _Win32Bridge() {
    _user32 = DynamicLibrary.open('user32.dll');
    _ucrt = DynamicLibrary.open('ucrtbase.dll');
    _findWindow = _user32.lookupFunction<_FindWindowNative, _FindWindowDart>(
      'FindWindowW',
    );
    _moveWindow = _user32.lookupFunction<_MoveWindowNative, _MoveWindowDart>(
      'MoveWindow',
    );
    _getWindowRect = _user32
        .lookupFunction<_GetWindowRectNative, _GetWindowRectDart>(
          'GetWindowRect',
        );
    _getClientRect = _user32
        .lookupFunction<_GetClientRectNative, _GetClientRectDart>(
          'GetClientRect',
        );
    _getDpiForWindow = _user32
        .lookupFunction<_GetDpiForWindowNative, _GetDpiForWindowDart>(
          'GetDpiForWindow',
        );
    _malloc = _ucrt.lookupFunction<_MallocNative, _MallocDart>('malloc');
    _free = _ucrt.lookupFunction<_FreeNative, _FreeDart>('free');
  }

  late final DynamicLibrary _user32;
  late final DynamicLibrary _ucrt;
  late final _FindWindowDart _findWindow;
  late final _MoveWindowDart _moveWindow;
  late final _GetWindowRectDart _getWindowRect;
  late final _GetClientRectDart _getClientRect;
  late final _GetDpiForWindowDart _getDpiForWindow;
  late final _MallocDart _malloc;
  late final _FreeDart _free;

  Pointer<Uint16> _toUtf16(String s) {
    final units = s.codeUnits;
    final ptr = _malloc((units.length + 1) * 2).cast<Uint16>();
    for (var i = 0; i < units.length; i++) {
      ptr[i] = units[i];
    }
    ptr[units.length] = 0;
    return ptr;
  }

  int findFlutterWindow() {
    final cls = _toUtf16('FLUTTER_RUNNER_WIN32_WINDOW');
    try {
      return _findWindow(cls, nullptr);
    } finally {
      _free(cls.cast<Uint8>());
    }
  }

  void resizeLogicalClient(int hwnd, int logicalWidth, int logicalHeight) {
    final dpi = _getDpiForWindow(hwnd);
    final scale = dpi > 0 ? dpi / 96.0 : 1.0;

    final winRect = _malloc(16).cast<_Rect>();
    final cliRect = _malloc(16).cast<_Rect>();
    try {
      _getWindowRect(hwnd, winRect);
      _getClientRect(hwnd, cliRect);
      final ncW =
          (winRect.ref.right - winRect.ref.left) -
          (cliRect.ref.right - cliRect.ref.left);
      final ncH =
          (winRect.ref.bottom - winRect.ref.top) -
          (cliRect.ref.bottom - cliRect.ref.top);
      final targetW = (logicalWidth * scale).round() + ncW;
      final targetH = (logicalHeight * scale).round() + ncH;
      _moveWindow(hwnd, 0, 0, targetW, targetH, 1);
    } finally {
      _free(winRect.cast<Uint8>());
      _free(cliRect.cast<Uint8>());
    }
  }
}

class _FixedClientIdNotifier extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23liScreenVerify';
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Captures real Windows runner screenshots at 900x600, 1280x800, 1440x900 dark & light',
    (tester) async {
      final win32 = _Win32Bridge();
      final hwnd = win32.findFlutterWindow();
      expect(hwnd, isNot(0));

      final fakeStorage = FakeStorageProvider(readOnlyPreview: false);
      final repos = await fakeStorage.listRepositories();
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: ProviderScope(
            overrides: [
              localDatabaseProvider.overrideWith((ref) {
                final db = LumesteadLocalDatabase(NativeDatabase.memory());
                ref.onDispose(db.close);
                return db;
              }),
              storageProvider.overrideWithValue(fakeStorage),
              repositoriesProvider.overrideWith((ref) async => repos),
              videoPlayerEngineFactoryProvider.overrideWithValue(
                () => FakeVideoPlayerEngine(),
              ),
              githubClientIdProvider.overrideWith(_FixedClientIdNotifier.new),
              onboardingCompletedProvider.overrideWith(
                () => OnboardingCompletedNotifier(true),
              ),
              authControllerProvider.overrideWith(FakeAuthController.new),
            ],
            child: const LumesteadApp(),
          ),
        ),
      );

      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.byType(LibraryScreen).evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle(const Duration(milliseconds: 500));

      final outDir = Directory('docs/development/evidence/windows');
      if (!outDir.existsSync()) outDir.createSync(recursive: true);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(LumesteadApp)),
      );

      Future<void> captureViewport(int w, int h, String themeName) async {
        win32.resizeLogicalClient(hwnd, w, h);
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
        await tester.pumpAndSettle(const Duration(milliseconds: 300));

        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final dpr = View.of(boundaryKey.currentContext!).devicePixelRatio;
        final Uint8List pngBytes = await tester.runAsync(() async {
          final img = await boundary.toImage(pixelRatio: dpr);
          try {
            final bd = await img.toByteData(format: ui.ImageByteFormat.png);
            return bd!.buffer.asUint8List();
          } finally {
            img.dispose();
          }
        }) as Uint8List;

        final file = File('${outDir.path}/win_${w}x${h}_$themeName.png');
        file.writeAsBytesSync(pngBytes, flush: true);
        expect(file.lengthSync(), greaterThan(5000));
      }

      container
          .read(brightnessProvider.notifier)
          .setBrightness(Brightness.dark);
      await tester.pumpAndSettle();
      for (final dim in const [(900, 600), (1280, 800), (1440, 900)]) {
        await captureViewport(dim.$1, dim.$2, 'dark');
      }

      container
          .read(brightnessProvider.notifier)
          .setBrightness(Brightness.light);
      await tester.pumpAndSettle();
      for (final dim in const [(900, 600), (1280, 800), (1440, 900)]) {
        await captureViewport(dim.$1, dim.$2, 'light');
      }
    },
  );
}
