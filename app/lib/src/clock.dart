// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';

/// Reads the current time: `DateTime.now` in the app, a fixed or stepped time in tests.
typedef Clock = ValueGetter<DateTime>;
