# ADR-001: State Management Selection

- **Status:** Locked (Phase 0)
- **Date:** 2026-12-04

## Context

Lumestead requires a predictable, testable state-management solution across a feature-first MVVM architecture (`go_router` navigation, Drift reactive SQLite streams, 20,000-item virtualised galleries, background upload queues, and multi-target DI where `StorageProvider` is swapped between `FakeStorageProvider`, `GitHubStorageProvider`, and `PreviewProxyStorageProvider`).

Candidate options shortlisted by the standing rules:
1. **Riverpod 3 (`flutter_riverpod: ^3.4.2`)** using explicit `NotifierProvider` / `AsyncNotifierProvider` / `StreamProvider` / `Provider`.
2. **Official Flutter Architecture Guide pattern** (`ChangeNotifier` + `ListenableBuilder` + Command objects + manual service locator / InheritedWidget DI).

## Evaluation Against Locked Criteria

| Criterion | Riverpod 3 (`flutter_riverpod`) | `ChangeNotifier` + `ListenableBuilder` |
| --- | --- | --- |
| **Testability** | `ProviderContainer` runs headless unit tests in pure Dart without `WidgetTester`; `ProviderScope.overrides` cleanly swaps `StorageProvider`, `AppDatabase`, and `SecureStorageAdapter`. | Requires manual factory/locator plumbing and explicit `dispose()` teardown in every test. |
| **Async list performance (20,000 items)** | `.select(...)` and `family` providers isolate item/selection updates so toggling selection or thumbnail load state only rebuilds affected tiles, not the entire grid. | `ChangeNotifier` broadcasts coarse-grained notifications unless split into per-item notifiers manually. |
| **Lifecycle safety** | Riverpod 3 introduces `ref.mounted` checks and automatic `autoDispose` for per-viewer/per-album providers, preventing post-dispose state mutations. | Manual `_disposed` tracking required across async gaps. |
| **DI ergonomics** | Compile-safe dependency graph between repositories, Drift DAOs, platform adapters, and view-models, directly integrable with `GoRouter` `refreshListenable` / auth redirects. | Requires a secondary DI mechanism (`get_it` or custom `InheritedWidget` tree). |

## Decision

Adopt **Riverpod 3 (`flutter_riverpod: ^3.4.2`)** without mandatory code-generation (`riverpod_generator` omitted to keep `build_runner` focused strictly on Drift and maximize transparency/compile speed). View-models are implemented as typed `Notifier` / `AsyncNotifier` classes inside each feature module, always checking `if (!ref.mounted) return;` after async boundaries.

## Consequences

- **Positive:** Clean headless testing of all repositories, sync engines, and view-models; fine-grained rebuilds in 20,000-item grids; single unified DI + state layer.
- **Negative:** Team must adhere to Riverpod 3 `Ref` semantics (no generic `Ref<T>`, guard `ref.mounted` after `await`).
- **Locked:** No re-evaluation in later phases without a formal superseding ADR.
