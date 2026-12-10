import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/features/settings/domain/settings_models.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/auth/presentation/auth_screen.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/secure_share_screen.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/collaboration/presentation/join_room_screen.dart';
import 'package:varian/features/home/presentation/project_route_screen.dart';
import 'package:varian/features/landing/presentation/landing_screen.dart';
import 'package:varian/features/meeting/data/meeting_configuration.dart';
import 'package:varian/features/meeting/data/meeting_media_credentials.dart';
import 'package:varian/features/meeting/data/meeting_media_port.dart';
import 'package:varian/features/meeting/data/meeting_repository.dart';
import 'package:varian/features/meeting/domain/meeting_models.dart';
import 'package:varian/features/meeting/presentation/meeting_screen.dart';
import 'package:varian/features/meeting/presentation/pre_join_screen.dart';
import 'package:varian/features/meeting/state/meeting_controller.dart';
import 'package:varian/features/notes/data/notes_canvas_repository.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/notes_canvas_board.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_template.dart';
import 'package:varian/features/notes/presentation/notes_canvas_screen.dart';
import 'package:varian/features/notes/presentation/notes_graph_screen.dart';
import 'package:varian/features/notes/presentation/notes_templates_screen.dart';
import 'package:varian/features/notes/presentation/notes_trash_screen.dart';
import 'package:varian/features/notes/presentation/notes_workspace_screen.dart';
import 'package:varian/features/notes/state/notes_offline_provider.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';
import 'package:varian/features/settings/presentation/settings_screen.dart';
import 'package:varian/features/settings/state/settings_controller.dart';
import 'package:varian/main.dart';

import '../test_app.dart';

const _accountId = 'audit-account-1';
const _projectId = 'seeded-local-project';
const _boardId = '70000000-0000-4000-8000-000000000001';
const _meetingId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _noteId = 'note-audit-1';

typedef _RouteProfile = ({
  String id,
  Size viewport,
  bool forceRtl,
  double textScale,
  bool boldText,
  bool highContrast,
  bool reducedMotion,
  bool keyboardOnly,
  AppColorTheme palette,
});

const _authenticatedProfiles = <_RouteProfile>[
  (
    id: 'compact LTR default',
    viewport: Size(390, 844),
    forceRtl: false,
    textScale: 1.0,
    boldText: false,
    highContrast: false,
    reducedMotion: false,
    keyboardOnly: false,
    palette: AppColorTheme.blueprint,
  ),
  (
    id: 'compact RTL accessibility stress',
    viewport: Size(390, 844),
    forceRtl: true,
    textScale: 2.0,
    boldText: true,
    highContrast: true,
    reducedMotion: true,
    keyboardOnly: true,
    palette: AppColorTheme.blueprint,
  ),
  (
    id: 'desktop LTR default',
    viewport: Size(1440, 900),
    forceRtl: false,
    textScale: 1.0,
    boldText: false,
    highContrast: false,
    reducedMotion: false,
    keyboardOnly: false,
    palette: AppColorTheme.blueprint,
  ),
];

String _encodeJwtPart(Object value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

Future<SupabaseClient> _createAuthenticatedClient() async {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-publishable-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/projects')) {
        return http.Response(
          jsonEncode([]),
          200,
          headers: {
            'content-type': 'application/json',
            'content-range': '0-0/0',
          },
          request: request,
        );
      }
      if (path.endsWith('/workspace_notes')) {
        return http.Response(
          jsonEncode([]),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      return http.Response(
        jsonEncode([]),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );
  final expires =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  final token =
      '${_encodeJwtPart({'alg': 'HS256'})}.${_encodeJwtPart({'sub': _accountId, 'exp': expires})}.signature';
  client.auth.stopAutoRefresh();
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': token,
      'token_type': 'bearer',
      'expires_at': expires,
      'expires_in': 3600,
      'refresh_token': 'audit-refresh-token',
      'user': {
        'id': _accountId,
        'email': 'audit@example.test',
        'app_metadata': {},
        'user_metadata': {},
        'aud': 'authenticated',
        'created_at': '2026-10-01T00:00:00Z',
      },
    }),
  );
  return client;
}

User _authenticatedUser() => const User(
  id: _accountId,
  email: 'audit@example.test',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-10-01T00:00:00Z',
  isAnonymous: false,
);

class _FixtureWorkspaceNotesNotifier extends WorkspaceNotesNotifier {
  _FixtureWorkspaceNotesNotifier(
    SupabaseClient super.client,
    WorkspaceNoteRepository super.repository,
  ) {
    final now = DateTime.utc(2026, 11, 28, 10);
    state = WorkspaceNotesState(
      accountId: _accountId,
      notes: [
        WorkspaceNote(
          id: _noteId,
          ownerUserId: _accountId,
          title: 'Design System Audit Note',
          markdownContent: '# Overview\nLinked to [[Architecture Plan]] #audit',
          createdAt: now,
          updatedAt: now,
        ),
        WorkspaceNote(
          id: 'note-audit-2',
          ownerUserId: _accountId,
          title: 'Architecture Plan',
          markdownContent: 'Referenced by [[Design System Audit Note]] #plan',
          createdAt: now,
          updatedAt: now,
        ),
      ],
      trashNotes: [
        WorkspaceNote(
          id: 'note-trash-1',
          ownerUserId: _accountId,
          title: 'Archived Draft',
          markdownContent: 'Recoverable note body',
          createdAt: now,
          updatedAt: now,
          deletedAt: now,
        ),
      ],
    );
  }

  @override
  Future<void> load() async {}

  @override
  Future<void> loadTrash() async {}

  @override
  Future<WorkspaceNote?> openNote(String noteId) async {
    for (final note in state.notes) {
      if (note.id == noteId) return note;
    }
    return null;
  }
}

class _FixtureWorkspaceNoteRepository extends WorkspaceNoteRepository {
  _FixtureWorkspaceNoteRepository(super.client);

  @override
  Future<List<WorkspaceNoteTemplate>> listTemplates({
    String? projectId,
    String? expectedAccountId,
  }) async {
    final now = DateTime.utc(2026, 11, 28, 10);
    return [
      WorkspaceNoteTemplate(
        id: 'template-audit-1',
        ownerUserId: _accountId,
        projectId: projectId,
        title: 'Sprint Design Review',
        markdownContent: '# Review\n- Goals\n- Findings',
        createdAt: now,
        updatedAt: now,
        createdBy: _accountId,
      ),
    ];
  }
}

class _FixtureNotesCanvasRepository extends NotesCanvasRepository {
  _FixtureNotesCanvasRepository(super.client);

  NotesCanvasBoard _board({String? projectId}) {
    final doc = NotesCanvasDocument.fromState(
      _boardId,
      NotesCanvasBoardState(
        cards: const [
          NotesCanvasTextCard(
            id: '80000000-0000-4000-8000-000000000001',
            x: 40,
            y: 40,
            width: 220,
            height: 120,
            markdown: 'Blueprint layout review note card',
          ),
        ],
      ),
    );
    final now = DateTime.utc(2026, 11, 28, 10);
    return NotesCanvasBoard(
      id: _boardId,
      ownerUserId: _accountId,
      createdBy: _accountId,
      projectId: projectId,
      title: 'Studio Moodboard',
      state: doc.boardState,
      crdtSnapshot: doc.snapshotState(),
      versionVector: doc.versionVector,
      revision: 1,
      snapshotServerSequence: 0,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<List<NotesCanvasBoard>> listBoards({
    required String? projectId,
    required String expectedAccountId,
  }) async => [_board(projectId: projectId)];

  @override
  Future<NotesCanvasBoard> getBoard({
    required String boardId,
    required String expectedAccountId,
  }) async => _board();
}

class _FixtureTabController extends ActiveDocumentTabController {
  _FixtureTabController(super.ref) : _ref = ref;

  final Ref _ref;

  @override
  Future<void> select(OpenDocumentTab tab) async {
    _ref.read(activeDocumentTabProvider.notifier).state = tab;
  }
}

class _FixtureMeetingRepository extends MeetingRepository {
  _FixtureMeetingRepository() : super(null);

  @override
  Future<MeetingSession> joinMeeting({required String meetingId}) async =>
      MeetingSession(
        id: meetingId,
        projectId: _projectId,
        provider: 'livekit',
        providerRoomName: 'room-$meetingId',
        status: MeetingStatus.connected,
        createdBy: _accountId,
        createdAt: DateTime.utc(2026, 11, 28),
      );

  @override
  Future<MeetingMediaCredentials> requestToken({
    required String meetingId,
  }) async => MeetingMediaCredentials.fromProviderValues(
    token: 'fixture-token',
    serverUrl: 'wss://meeting.example.test',
    expiresAt: DateTime.utc(2099),
    identity: _accountId,
  );

  @override
  Stream<MeetingSession> watchMeeting(String meetingId) => const Stream.empty();
}

class _FixtureMeetingMedia implements MeetingMediaPort {
  final _events = StreamController<MeetingMediaEvent>.broadcast(sync: true);

  @override
  bool get canPublish => true;

  @override
  String? get localIdentity => _accountId;

  @override
  Widget? buildVideoSurface(MeetingVideoSurface surface) => null;

  @override
  Stream<MeetingMediaEvent> get events => _events.stream;

  @override
  Future<void> connect({required MeetingMediaCredentials credentials}) async {}

  @override
  Future<void> updateToken({
    required MeetingMediaCredentials credentials,
  }) async {}

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {}

  @override
  Future<void> setCameraEnabled(bool enabled) async {}

  @override
  Future<void> setScreenShareEnabled(bool enabled) async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async => _events.close();
}

Future<GoRouter> _mountProductionApp(
  WidgetTester tester,
  _RouteProfile profile, {
  required bool authenticated,
  bool bootstrapReady = true,
  bool loadRealFonts = false,
}) async {
  final previousFocusStrategy = FocusManager.instance.highlightStrategy;
  tester.view.physicalSize = profile.viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  if (loadRealFonts) {
    await loadVarianGoldenAssets(tester);
  }

  final now = DateTime.utc(2026, 11, 28, 9);
  final seededProject = LocalProjectMetadata(
    id: _projectId,
    name: 'Audit Sample Canvas',
    createdAt: now,
    updatedAt: now,
    cloudOwnerId: authenticated ? _accountId : null,
  );
  final seededDoc = CanvasDocument(
    projectId: _projectId,
    updatedAt: now,
    nodes: [
      CanvasNode(
        id: 'audit-rect-1',
        type: NodeType.rectangle,
        name: 'Blueprint Hero Card',
        x: 80,
        y: 80,
        width: 240,
        height: 140,
        payload: ShapePayload(
          fill: CanvasBlueprintDefaults.shapeFill,
          stroke: CanvasBlueprintDefaults.shapeStroke,
        ),
      ),
    ],
  );

  SharedPreferences.setMockInitialValues({
    'cfg_accessibility_settings': jsonEncode({
      'reducedMotion': profile.reducedMotion,
      'highContrast': profile.highContrast,
      'keyboardOnly': profile.keyboardOnly,
      'largerText': profile.textScale > 1,
      'alwaysShowFocus': profile.keyboardOnly,
      'locale': 'en',
      'textScaleFactor': profile.textScale,
      'forceRtl': profile.forceRtl,
    }),
    'ccs_local_projects_list': jsonEncode([seededProject.toJson()]),
    'ccs_doc_$_projectId': jsonEncode(seededDoc.toJson()),
  });

  if (authenticated && bootstrapReady) {
    defaultSupabaseBootstrap.markReady();
  } else {
    defaultSupabaseBootstrap.markUnavailable();
  }
  addTearDown(defaultSupabaseBootstrap.markUnavailable);

  final preferences = await SharedPreferences.getInstance();
  final settingsRepository = SettingsRepository(preferences: preferences);
  await settingsRepository.update<AppColorTheme>(
    scope: SettingsScope.device,
    subjectId: 'runtime',
    setting: 'color_theme',
    fallback: AppColorTheme.blueprint,
    codec: const AppColorThemeCodec(),
    change: (_) => profile.palette,
  );
  if (authenticated) {
    await settingsRepository.update<AppColorTheme>(
      scope: SettingsScope.user,
      subjectId: _accountId,
      setting: 'color_theme',
      fallback: AppColorTheme.blueprint,
      codec: const AppColorThemeCodec(),
      change: (_) => profile.palette,
    );
  }
  final durableStore = DurableProjectStore(
    database: ProjectDurableDatabase(NativeDatabase.memory()),
  );
  addTearDown(durableStore.close);

  SupabaseClient? client;
  _FixtureWorkspaceNoteRepository? noteRepository;
  _FixtureNotesCanvasRepository? canvasRepository;
  if (authenticated) {
    client = await _createAuthenticatedClient();
    addTearDown(() => client!.auth.stopAutoRefresh());
    noteRepository = _FixtureWorkspaceNoteRepository(client);
    canvasRepository = _FixtureNotesCanvasRepository(client);
  }

  final meetingMedia = _FixtureMeetingMedia();
  addTearDown(meetingMedia.dispose);

  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(FocusManager.instance.highlightStrategy, previousFocusStrategy);
  });

  final overrides = <Override>[
    durableProjectStoreProvider.overrideWithValue(durableStore),
    settingsRepositoryProvider.overrideWithValue(settingsRepository),
    supabaseClientProvider.overrideWithValue(client),
    if (authenticated) ...[
      authUserProvider.overrideWith(
        (ref) => Stream.value(_authenticatedUser()),
      ),
      notesOfflineServiceProvider.overrideWithValue(null),
      workspaceNoteRepositoryProvider.overrideWithValue(noteRepository!),
      workspaceNotesProvider.overrideWith(
        (ref) => _FixtureWorkspaceNotesNotifier(client!, noteRepository!),
      ),
      workspaceScopedNoteFoldersProvider.overrideWith(
        (ref, scope) async => const [],
      ),
      workspaceNoteFoldersProvider.overrideWith(
        (ref, accountId) async => const [],
      ),
      workspacePinnedNotesProvider.overrideWith(
        (ref, accountId) async => const [],
      ),
      notesCanvasRepositoryProvider.overrideWithValue(canvasRepository!),
      activeDocumentTabControllerProvider.overrideWith(
        (ref) => _FixtureTabController(ref),
      ),
      meetingConfigurationProvider.overrideWithValue(
        MeetingConfiguration(
          isEnabled: true,
          serverUrl: 'wss://meeting.example.test',
          maxParticipants: 8,
        ),
      ),
      meetingRepositoryProvider.overrideWith(
        (ref, projectId) => _FixtureMeetingRepository(),
      ),
      meetingMediaPortProvider.overrideWith((ref, projectId) => meetingMedia),
    ],
    sharedCanvasReaderProvider.overrideWithValue(({
      required String projectId,
      required String token,
      String? passwordDigest,
    }) async {
      if (token == 'missing-token') {
        throw StateError('No shared canvas in local fixture.');
      }
      return SharedCanvasData(
        document: CanvasDocument(
          projectId: projectId,
          updatedAt: now,
          nodes: seededDoc.nodes,
        ),
        embedEnabled: false,
        watermarkEnabled: true,
      );
    }),
  ];

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(boldText: profile.boldText),
          child: const CreativeCanvasApp(),
        ),
      ),
    ),
  );
  await _pumpBounded(tester);

  final navigationHost = find.byType(Navigator).first;
  expect(navigationHost, findsOneWidget);
  return GoRouter.of(tester.element(navigationHost));
}

Future<void> _pumpBounded(WidgetTester tester, {int maxSteps = 20}) async {
  for (var i = 0; i < maxSteps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('Auth route guard preservation', () {
    testWidgets(
      'protected routes still redirect to /auth when session is absent',
      (tester) async {
        final router = await _mountProductionApp(
          tester,
          _authenticatedProfiles.first,
          authenticated: false,
          bootstrapReady: false,
        );
        router.go('/notes');
        await _pumpBounded(tester);
        expect(router.routeInformationProvider.value.uri.path, '/notes');
        expect(find.byType(NotesWorkspaceScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        for (final path in const [
          '/canvas/save',
          '/join?roomId=123456',
          '/meeting/$_meetingId?projectId=$_projectId',
        ]) {
          router.go(path);
          await _pumpBounded(tester);
          expect(
            router.routeInformationProvider.value.uri.path,
            '/auth',
            reason: '$path must remain protected when unauthenticated',
          );
          expect(find.byType(AuthScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('Authenticated production-router coverage matrix', () {
    final authenticatedRoutes = <({String location, Type host, String? text})>[
      (location: '/canvas/save', host: CanvasScreen, text: null),
      (location: '/notes', host: NotesWorkspaceScreen, text: 'Notes'),
      (
        location: '/notes/$_noteId',
        host: NotesWorkspaceScreen,
        text: 'Design System Audit Note',
      ),
      (location: '/notes/canvas', host: NotesCanvasScreen, text: null),
      (
        location: '/notes/canvas/$_boardId',
        host: NotesCanvasScreen,
        text: null,
      ),
      (
        location: '/notes/templates',
        host: NotesTemplatesScreen,
        text: 'Sprint Design Review',
      ),
      (
        location: '/notes/trash',
        host: NotesTrashScreen,
        text: 'Archived Draft',
      ),
      (location: '/notes/graph', host: NotesGraphScreen, text: null),
      (location: '/project/$_projectId', host: ProjectRouteScreen, text: null),
      (
        location: '/project/$_projectId?role=editor',
        host: ProjectRouteScreen,
        text: null,
      ),
      (location: '/join?roomId=123456', host: JoinRoomScreen, text: null),
      (
        location: '/meeting/$_meetingId?projectId=$_projectId',
        host: PreJoinScreen,
        text: 'Ready to join?',
      ),
      (
        location: '/meeting/$_meetingId/stage?projectId=$_projectId',
        host: MeetingScreen,
        text: null,
      ),
      (
        location: '/share/published-doc?token=valid-token',
        host: SecureShareScreen,
        text: 'PUBLISHED PREVIEW',
      ),
      (
        location: '/share/published-doc?token=valid-token&embed=1',
        host: SecureShareScreen,
        text: 'Embedding is disabled for this published snapshot.',
      ),
    ];

    for (final profile in _authenticatedProfiles) {
      for (final route in authenticatedRoutes) {
        testWidgets(
          'authenticated ${route.location} renders ${route.host} in ${profile.id}',
          (tester) async {
            final router = await _mountProductionApp(
              tester,
              profile,
              authenticated: true,
            );
            router.go(route.location);
            await _pumpBounded(tester);

            final host = find.byType(route.host);
            expect(host, findsOneWidget, reason: route.location);
            if (route.text != null) {
              expect(
                find.textContaining(route.text!),
                findsWidgets,
                reason: '${route.location} should render ${route.text}',
              );
            }

            final context = tester.element(host);
            expect(
              Directionality.of(context),
              profile.forceRtl ? TextDirection.rtl : TextDirection.ltr,
            );
            expect(
              MediaQuery.disableAnimationsOf(context),
              profile.reducedMotion,
            );
            expect(MediaQuery.highContrastOf(context), profile.highContrast);
            expect(MediaQuery.boldTextOf(context), profile.boldText);
            expect(
              MediaQuery.textScalerOf(context).scale(10),
              closeTo(10 * profile.textScale, 0.001),
            );

            final bounds = tester.getRect(host);
            expect(
              bounds.left,
              greaterThanOrEqualTo(0),
              reason: route.location,
            );
            expect(bounds.top, greaterThanOrEqualTo(0), reason: route.location);
            expect(
              bounds.right,
              lessThanOrEqualTo(profile.viewport.width),
              reason: route.location,
            );
            expect(
              bounds.bottom,
              lessThanOrEqualTo(profile.viewport.height),
              reason: route.location,
            );
            expect(tester.takeException(), isNull, reason: route.location);
          },
        );
      }
    }
  });

  group('Available-theme production-router matrix', () {
    final paletteRoutes = <({String location, Type host, bool auth})>[
      (location: '/', host: CanvasScreen, auth: false),
      (location: '/plus', host: LandingScreen, auth: false),
      (
        location: '/studio',
        host: CanvasScreen,
        auth: false,
      ), // legacy redirect to /
      (location: '/settings/accessibility', host: SettingsScreen, auth: false),
      (location: '/auth', host: AuthScreen, auth: false),
      (location: '/notes', host: NotesWorkspaceScreen, auth: true),
    ];

    for (final palette in appColorThemeChoices) {
      for (final route in paletteRoutes) {
        testWidgets(
          'palette ${palette.name} applies cleanly on ${route.location}',
          (tester) async {
            final profile = (
              id: 'palette-${palette.name}',
              viewport: const Size(1024, 768),
              forceRtl: false,
              textScale: 1.0,
              boldText: false,
              highContrast: false,
              reducedMotion: false,
              keyboardOnly: false,
              palette: palette,
            );
            final router = await _mountProductionApp(
              tester,
              profile,
              authenticated: route.auth,
            );
            router.go(route.location);
            await _pumpBounded(tester);

            final host = find.byType(route.host);
            expect(host, findsOneWidget);
            final tokens = Theme.of(tester.element(host)).appTokens;
            final expected = AppTokens.forPalette(palette);
            expect(tokens.canvas, expected.canvas);
            expect(tokens.panel, expected.panel);
            expect(tokens.accent, expected.accent);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('Real-font boldText and textScale reflow matrix', () {
    const viewports = <(String, Size)>[
      ('narrow_360', Size(360, 640)),
      ('tablet_840', Size(840, 900)),
    ];
    const scales = <double>[1.0, 1.3, 1.5, 2.0];
    final routes = <({String location, Type host})>[
      (location: '/', host: CanvasScreen),
      (location: '/plus', host: LandingScreen),
      (location: '/studio', host: CanvasScreen), // legacy redirect to /
      (location: '/settings/accessibility', host: SettingsScreen),
      (location: '/auth', host: AuthScreen),
    ];

    for (final (viewportName, size) in viewports) {
      for (final scale in scales) {
        for (final bold in const <bool>[false, true]) {
          for (final route in routes) {
            testWidgets(
              '${route.location} fits $viewportName @ ${scale}x${bold ? ' bold' : ''}',
              (tester) async {
                final profile = (
                  id: '$viewportName-${scale}x-$bold',
                  viewport: size,
                  forceRtl: false,
                  textScale: scale,
                  boldText: bold,
                  highContrast: false,
                  reducedMotion: true,
                  keyboardOnly: false,
                  palette: AppColorTheme.blueprint,
                );
                final router = await _mountProductionApp(
                  tester,
                  profile,
                  authenticated: false,
                  loadRealFonts: true,
                );
                router.go(route.location);
                await _pumpBounded(tester);

                final host = find.byType(route.host);
                expect(host, findsOneWidget);
                final bounds = tester.getRect(host);
                expect(bounds.left, greaterThanOrEqualTo(0));
                expect(bounds.top, greaterThanOrEqualTo(0));
                expect(bounds.right, lessThanOrEqualTo(size.width));
                expect(bounds.bottom, lessThanOrEqualTo(size.height));
                expect(tester.takeException(), isNull);
              },
            );
          }
        }
      }
    }
  });
}
