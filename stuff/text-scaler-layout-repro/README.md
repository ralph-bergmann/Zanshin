# text_scaler_layout_repro

Widget tests that reproduce a bug in Flutter: at the default text size, every rebuild of an `EditableText` asks for a
layout. The system's text scaler equals `TextScaler.noScaling`, but `TextScaler.noScaling` does not equal the system's text
scaler, so `RenderEditable` takes the same scaler for a new one each time.

On macOS the bug is visible: a text field in a `SingleChildScrollView` jumps when a trackpad bounce moves it out from under
the resting mouse pointer.

## Run

```bash
flutter test
```

Three of the five tests fail, with Flutter master 3.52.0-0.1.pre (5a1b24f9ad). The two that pass run the same steps with
`TextScaler.linear(1)`, which has the same size. Once Flutter has fixed the bug, all five pass.

Reported as https://github.com/flutter/flutter/issues/198906, with the cause. `flutter-issue-draft.md` is its text. Once all
five tests pass, the linear text scaler in Zanshin's Config file editor
(`app/lib/src/features/settings/settings_config_file_page.dart`) can go.
