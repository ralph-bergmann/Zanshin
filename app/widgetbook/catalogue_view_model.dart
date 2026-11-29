// SPDX-License-Identifier: MIT

import 'package:flutter/foundation.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:inject_flutter/inject_flutter.dart';

/// A [ViewModelFactory] whose view model [create] makes: the catalogue's stand-in for the factory inject.dart
/// generates. The [ViewModelBuilder] it returns calls [create] once, when it is first built, and disposes the model
/// with itself.
ViewModelFactory<T> catalogueViewModelFactory<T extends ChangeNotifier>(ValueGetter<T> create) =>
    ({required builder, key, init, loading, error, child}) =>
        // WHY: build_runner does not read app/widgetbook, so the catalogue has no generated factory;
        // no accepted reason, for Ralph.
        // ignore: inject_lints/avoid_manual_view_model_builder
        ViewModelBuilder<T>(
          key: key,
          viewModelProvider: _CatalogueViewModel<T>(create),
          init: init,
          loading: loading,
          error: error,
          builder: builder,
          child: child,
        );

/// The [Provider] that hands the [ViewModelBuilder] its view model. It is named after the file, as
/// `extra_lints/prefer_match_file_name` asks of a file's first class.
class _CatalogueViewModel<T> implements Provider<T> {
  const _CatalogueViewModel(this._create);

  final ValueGetter<T> _create;

  @override
  T get() => _create();
}
