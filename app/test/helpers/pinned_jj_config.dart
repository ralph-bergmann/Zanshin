// SPDX-License-Identifier: MIT

import 'dart:io';

/// Whether jj's user config dir is the gate's throwaway one: `cargo make test-app` pins `XDG_CONFIG_HOME` to
/// `target/test-xdg-config`, so a test may write jj config or rely on jj's defaults there.
bool get jjConfigPinned => Platform.environment['XDG_CONFIG_HOME']?.endsWith('/target/test-xdg-config') ?? false;

/// The `skip:` reason for a test that needs [jjConfigPinned]: set under a plain `flutter test`, which leaves the
/// developer's own jj config in place; null when it is pinned, and under cargo make, where an unpinned config must fail
/// the test instead of hiding it.
String? get unpinnedJjConfigSkip => jjConfigPinned || Platform.environment.containsKey('CARGO_MAKE')
    ? null
    : 'needs the pinned jj config — run via `cargo make test-app`';
