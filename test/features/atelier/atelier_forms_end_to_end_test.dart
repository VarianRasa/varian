import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/remote/supabase_app_config.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/atelier/data/atelier_forms_repository.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

import '../../test_app.dart';

class _InMemoryFormsLocalStore implements AtelierFormsLocalStore {
  final Map<String, List<AtelierFormSubmission>> _submissions = {};

  @override
  Future<List<AtelierFormSubmission>> loadSubmissions({
    required String scopeKey,
    required String projectId,
  }) async => List<AtelierFormSubmission>.unmodifiable(
    _submissions['$scopeKey:$projectId'] ?? const [],
  );

  @override
  Future<void> saveSubmissions(
    List<AtelierFormSubmission> submissions, {
    required String scopeKey,
    required String projectId,
  }) async {
    _submissions['$scopeKey:$projectId'] = List.of(submissions);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SupabaseAppConfig Atelier Forms endpoint', () {
    test('resolves hosted HTTPS and loopback HTTP endpoints safely', () {
      expect(
        SupabaseAppConfig.resolveAtelierFormSubmitUri(
          supabaseUrl: 'https://jnpxpylzzskaukgwhuzg.supabase.co/',
        ).toString(),
        'https://jnpxpylzzskaukgwhuzg.supabase.co/functions/v1/form-submit',
      );
      expect(
        SupabaseAppConfig.resolveAtelierFormSubmitUri(
          supabaseUrl: 'http://127.0.0.1:54331',
        ).toString(),
        'http://127.0.0.1:54331/functions/v1/form-submit',
      );
      expect(
        SupabaseAppConfig.resolveAtelierFormSubmitUri(
          supabaseUrl: 'http://example.com',
        ),
        isNull,
      );
      expect(
        SupabaseAppConfig.resolveAtelierFormSubmitUri(
          supabaseUrl: 'https://user:pass@example.com',
        ),
        isNull,
      );
      expect(
        SupabaseAppConfig.resolveAtelierFormSubmitUri(
          supabaseUrl: 'https://example.com\n',
        ),
        isNull,
      );
      expect(
        SupabaseAppConfig.atelierFormSubmitEndpoint,
        endsWith('/functions/v1/form-submit'),
      );
    });
  });

  group('AtelierFormsRepository CSV export', () {
    test('neutralizes spreadsheet formulas and quotes commas/newlines', () {
      final csv = AtelierFormsRepository.exportSubmissionsCsv([
        AtelierFormSubmission(
          id: 'sub-1',
          projectId: 'proj-1',
          pageId: 'page-home',
          formName: 'Contact, Main',
          payload: const {
            'email': 'ada@example.com',
            'note': '=CMD("calc")',
            'phone': '+628123',
            'handle': '@varian',
            'delta': '-10',
          },
          status: AtelierFormSubmissionStatus.newSubmission,
          createdAt: DateTime.utc(2026, 12, 28, 10, 0, 0),
        ),
      ]);

      final lines = csv.trim().split('\n');
      expect(
        lines.first,
        'id,created_at,form_name,page_id,status,delta,email,handle,note,phone',
      );
      expect(lines[1], contains('"Contact, Main"'));
      expect(lines[1], contains("'-10"));
      expect(lines[1], contains("'@varian"));
      expect(lines[1], contains('"\'=CMD(""calc"")"'));
      expect(lines[1], contains("'+628123"));
    });
  });

  group('DevFrameworkCodegen progressive form runtime', () {
    test('emits data-varian-form and fetch script only for Atelier forms', () {
      final formNode = CanvasNode(
        id: 'form-1',
        pageId: 'page-home',
        type: NodeType.frame,
        name: 'Newsletter',
        x: 0,
        y: 0,
        width: 400,
        height: 160,
        payload: FramePayload(name: 'Newsletter').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(tag: 'form'),
          ),
        ),
      );
      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [formNode],
        formSubmitEndpoint:
            'https://jnpxpylzzskaukgwhuzg.supabase.co/functions/v1/form-submit',
        projectId: 'proj-1',
        pageId: 'page-home',
      );
      expect(html, contains('data-varian-form="true"'));
      expect(html, contains('name="_varian_hp"'));
      expect(html, contains('name="project_id" value="proj-1"'));
      expect(
        html,
        contains(
          "document.querySelectorAll('form[data-varian-form=\"true\"]')",
        ),
      );
      expect(html, contains('data-varian-form-status'));

      // External action form must NOT get the Atelier runtime script.
      final externalFormNode = CanvasNode(
        id: 'form-ext',
        pageId: 'page-home',
        type: NodeType.frame,
        name: 'External',
        x: 0,
        y: 0,
        width: 400,
        height: 160,
        payload: FramePayload(name: 'External').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              tag: 'form',
              attributes: [MapEntry('action', 'https://external.example/post')],
            ),
          ),
        ),
      );
      final externalHtml = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [externalFormNode],
        formSubmitEndpoint:
            'https://jnpxpylzzskaukgwhuzg.supabase.co/functions/v1/form-submit',
        projectId: 'proj-1',
      );
      expect(externalHtml, isNot(contains('data-varian-form="true"')));
      expect(externalHtml, isNot(contains('data-varian-form-status')));
    });
  });

  group('AtelierFormsInboxPanel & AtelierSitePublishPanel integration', () {
    testWidgets(
      'Inbox shows endpoint bar, copies URL, and exports submissions CSV',
      (tester) async {
        String? copiedClipboardText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedClipboardText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final store = _InMemoryFormsLocalStore();
        final repo = AtelierFormsRepository(localStore: store);
        await repo.seedLocalSubmission(
          AtelierFormSubmission(
            id: 'sub-42',
            projectId: 'proj-atelier',
            formName: 'Waitlist',
            payload: const {'email': 'founder@varian.dev'},
            createdAt: DateTime.utc(2026, 12, 28, 12, 0),
          ),
        );

        String? savedFileName;
        Uint8List? savedBytes;
        final saver = ExportFileSaver(
          isWeb: false,
          saveFile:
              ({
                required String fileName,
                required Uint8List bytes,
                required String mimeType,
                String? dialogTitle,
              }) async {
                savedFileName = fileName;
                savedBytes = bytes;
                return Uri.file('/tmp/$fileName');
              },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [atelierFormsRepositoryProvider.overrideWithValue(repo)],
            child: testApp(
              SizedBox(
                width: 420,
                height: 600,
                child: AtelierFormsInboxPanel(
                  projectId: 'proj-atelier',
                  fileSaver: saver,
                  formSubmitEndpoint:
                      'https://jnpxpylzzskaukgwhuzg.supabase.co/functions/v1/form-submit',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-forms-endpoint-bar')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('atelier-forms-copy-endpoint')),
        );
        await tester.pumpAndSettle();
        expect(
          copiedClipboardText,
          'https://jnpxpylzzskaukgwhuzg.supabase.co/functions/v1/form-submit',
        );

        await tester.tap(
          find.byKey(const ValueKey('atelier-forms-export-csv')),
        );
        await tester.pumpAndSettle();
        expect(savedFileName, 'proj-atelier-form-submissions.csv');
        expect(savedBytes, isNotNull);
        final decodedCsv = utf8.decode(savedBytes!);
        expect(decodedCsv, contains('founder@varian.dev'));
        expect(decodedCsv, contains('Waitlist'));
      },
    );

    testWidgets(
      'Site Publish panel compiles <form> with default Atelier form endpoint',
      (tester) async {
        Uint8List? savedZipBytes;
        final saver = ExportFileSaver(
          isWeb: false,
          saveFile:
              ({
                required String fileName,
                required Uint8List bytes,
                required String mimeType,
                String? dialogTitle,
              }) async {
                savedZipBytes = bytes;
                return Uri.file('/tmp/$fileName');
              },
        );

        final formNode = CanvasNode(
          id: 'contact-form',
          pageId: 'home',
          type: NodeType.frame,
          name: 'Contact',
          x: 0,
          y: 0,
          width: 480,
          height: 220,
          payload: FramePayload(name: 'Contact').withStackiStyle(
            const StackiStyle(
              settingsAttributes: StackiSettingsAttributes(tag: 'form'),
            ),
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              SizedBox(
                width: 460,
                height: 700,
                child: AtelierSitePublishPanel(
                  projectId: 'proj-site-1',
                  pages: const [
                    CanvasPage(
                      id: 'home',
                      name: 'Home',
                      slug: 'index',
                      order: 0,
                    ),
                  ],
                  nodes: [formNode],
                  fileSaver: saver,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-publish-form-endpoint')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('atelier-publish-download-zip')),
        );
        await tester.pumpAndSettle();

        expect(savedZipBytes, isNotNull);
        final archive = ZipDecoder().decodeBytes(savedZipBytes!);
        final indexFile = archive.files.firstWhere(
          (f) => f.name == 'index.html',
        );
        final html = utf8.decode(indexFile.content as List<int>);
        expect(html, contains('/functions/v1/form-submit'));
        expect(html, contains('data-varian-form="true"'));
        expect(html, contains('name="project_id" value="proj-site-1"'));
      },
    );
  });

  group('Hosting destination RPC & Edge Function CORS contract', () {
    test('SQL RPC enforces owner-only auth, <= 10 cap, and fixed search_path', () {
      final sql = File(
        'supabase/migrations/20261228224500_atelier_hosting_destination_rpc.sql',
      ).readAsStringSync().replaceAll('\r\n', '\n').toLowerCase();

      expect(
        sql,
        contains(
          'create or replace function public.upsert_atelier_hosting_destination(',
        ),
      );
      expect(sql, contains('security definer'));
      expect(sql, contains('set search_path = public'));
      expect(sql, contains('public.is_non_anonymous_user()'));
      expect(sql, contains('public.is_project_owner(p_project_id)'));
      expect(sql, contains('v_dest_count >= 10'));
      expect(
        sql,
        contains(
          'revoke all on function public.upsert_atelier_hosting_destination(',
        ),
      );
      expect(sql, contains('from public, anon'));
      expect(sql, contains('to authenticated'));
    });

    test(
      'form-submit checks registered project_publishing_destinations origins',
      () {
        final fn = File(
          'supabase/functions/form-submit/index.ts',
        ).readAsStringSync().replaceAll('\r\n', '\n');

        expect(fn, contains('isRegisteredDestinationOrigin'));
        expect(fn, contains('project_publishing_destinations'));
        expect(
          fn,
          contains(
            'isRegisteredDestinationOrigin(\n          origin,\n          projectId,',
          ),
        );
      },
    );
  });
}
