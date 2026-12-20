// The custom comparator reads local files. Browser tests use Flutter's default.
export 'support/golden_config_web.dart'
    if (dart.library.io) 'support/golden_config_io.dart'
    show testExecutable;
