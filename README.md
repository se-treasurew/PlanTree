# PlanTree

Local-first multi-scale calendar and task planner (Day / Week / Month / Year + Cross-Scale Review Tree + Optional Day Timeline) built with Flutter for Windows Desktop.

## Verified Toolchain & Dependency Baseline (Slice 1)

| Component | Verified Version |
| :--- | :--- |
| Flutter SDK | `3.50.1` (`channel stable`) |
| Dart SDK | `3.14.0` (`windows_x64`) |
| Visual Studio C++ | Visual Studio Build Tools 2026 `18.5.1` + Windows SDK `10.0.26100.0` |
| `material_ui` | `1.11.1` (Flutter 3.50 official Material package) |
| `flutter_riverpod` | `3.5.0` |
| `drift` / `drift_flutter` | `2.35.4` / `0.3.1` (`sqlite3.dll` bundled via native assets) |
| `drift_dev` / `build_runner` | `2.35.3` / `2.17.1` |
| `file_selector` | `1.1.0` |
| `window_manager` | `0.7.1` (`nativeapi 0.6.2` non-deprecated API) |
| `tray_manager` | `0.9.1` (`nativeapi 0.6.2` non-deprecated API) |
| `local_notifier` | `0.1.6` |
| `launch_at_startup` | `0.5.1` |
| `uuid` / `intl` | `4.6.0` / `0.20.3` |

## Quality Gates

```powershell
dart analyze
flutter test
flutter build windows --release
```

See [AGENTS.md](AGENTS.md) for architecture, data model, UI system, and slice delivery rules.
