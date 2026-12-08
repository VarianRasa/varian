/// Persistable Notes workspace defaults (Obsidian-style Notes settings).
enum NotesDefaultViewMode { editing, reading, split }

NotesDefaultViewMode notesDefaultViewModeFromName(String? name) {
  for (final mode in NotesDefaultViewMode.values) {
    if (mode.name == name) return mode;
  }
  return NotesDefaultViewMode.editing;
}

class NotesSettings {
  const NotesSettings({
    this.defaultViewMode = NotesDefaultViewMode.editing,
    this.startWithLeftSidebarOpen = true,
    this.startWithRightSidebarOpen = true,
    this.sortAlphabeticalByDefault = false,
  });

  static const defaults = NotesSettings();

  final NotesDefaultViewMode defaultViewMode;
  final bool startWithLeftSidebarOpen;
  final bool startWithRightSidebarOpen;
  final bool sortAlphabeticalByDefault;

  NotesSettings copyWith({
    NotesDefaultViewMode? defaultViewMode,
    bool? startWithLeftSidebarOpen,
    bool? startWithRightSidebarOpen,
    bool? sortAlphabeticalByDefault,
  }) => NotesSettings(
    defaultViewMode: defaultViewMode ?? this.defaultViewMode,
    startWithLeftSidebarOpen:
        startWithLeftSidebarOpen ?? this.startWithLeftSidebarOpen,
    startWithRightSidebarOpen:
        startWithRightSidebarOpen ?? this.startWithRightSidebarOpen,
    sortAlphabeticalByDefault:
        sortAlphabeticalByDefault ?? this.sortAlphabeticalByDefault,
  );

  Map<String, dynamic> toJson() => {
    'defaultViewMode': defaultViewMode.name,
    'startWithLeftSidebarOpen': startWithLeftSidebarOpen,
    'startWithRightSidebarOpen': startWithRightSidebarOpen,
    'sortAlphabeticalByDefault': sortAlphabeticalByDefault,
  };

  static NotesSettings fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    bool readBool(String key, bool fallback) {
      final value = raw[key];
      return value is bool ? value : fallback;
    }

    return NotesSettings(
      defaultViewMode: notesDefaultViewModeFromName(
        raw['defaultViewMode']?.toString(),
      ),
      startWithLeftSidebarOpen: readBool(
        'startWithLeftSidebarOpen',
        defaults.startWithLeftSidebarOpen,
      ),
      startWithRightSidebarOpen: readBool(
        'startWithRightSidebarOpen',
        defaults.startWithRightSidebarOpen,
      ),
      sortAlphabeticalByDefault: readBool(
        'sortAlphabeticalByDefault',
        defaults.sortAlphabeticalByDefault,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NotesSettings &&
      other.defaultViewMode == defaultViewMode &&
      other.startWithLeftSidebarOpen == startWithLeftSidebarOpen &&
      other.startWithRightSidebarOpen == startWithRightSidebarOpen &&
      other.sortAlphabeticalByDefault == sortAlphabeticalByDefault;

  @override
  int get hashCode => Object.hash(
    defaultViewMode,
    startWithLeftSidebarOpen,
    startWithRightSidebarOpen,
    sortAlphabeticalByDefault,
  );
}
