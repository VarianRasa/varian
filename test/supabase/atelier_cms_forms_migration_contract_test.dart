import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract tests for Wave 5A SQL migration (`20261228150000_atelier_cms_forms_domains.sql`)
/// and the `form-submit` Deno Edge Function (`supabase/functions/form-submit/index.ts`).
void main() {
  final migration = File(
    'supabase/migrations/20261228150000_atelier_cms_forms_domains.sql',
  ).readAsStringSync().replaceAll('\r\n', '\n').toLowerCase();

  final formSubmitFn = File(
    'supabase/functions/form-submit/index.ts',
  ).readAsStringSync().replaceAll('\r\n', '\n');

  group('Wave 5A SQL migration contract', () {
    test('defines cms_collections and cms_items with constraints and triggers', () {
      expect(
        migration,
        contains('create table if not exists public.cms_collections'),
      );
      expect(migration, contains('unique (project_id, slug)'));
      expect(migration, contains('schema_json jsonb not null'));
      expect(migration, contains('source_json jsonb not null'));
      expect(
        migration,
        contains('create table if not exists public.cms_items'),
      );
      expect(
        migration,
        contains('references public.cms_collections(id) on delete cascade'),
      );
      expect(migration, contains("check (status in ('draft', 'published'))"));
      expect(migration, contains('unique (collection_id, slug)'));
      expect(
        migration,
        contains(
          'create or replace function public.validate_cms_item_project_match()',
        ),
      );
      expect(migration, contains('set search_path = public'));
      expect(
        migration,
        contains(
          'revoke all on function public.validate_cms_item_project_match() from public, anon, authenticated',
        ),
      );
    });

    test(
      'locks down atelier_form_submissions to service-role intake only with fail-closed RLS',
      () {
        expect(
          migration,
          contains(
            'create table if not exists public.atelier_form_submissions',
          ),
        );
        expect(
          migration,
          contains("check (status in ('new', 'read', 'archived', 'spam'))"),
        );
        expect(
          migration,
          contains("check (ip_hash = '' or ip_hash ~ '^[0-9a-f]{64}\$')"),
        );
        expect(
          migration,
          contains(
            'alter table public.atelier_form_submissions enable row level security',
          ),
        );
        expect(
          migration,
          contains(
            'revoke all on public.atelier_form_submissions from public, anon',
          ),
        );
        expect(
          migration,
          contains(
            'revoke insert on public.atelier_form_submissions from authenticated',
          ),
        );
        expect(
          migration,
          contains(
            'grant select, update, delete on public.atelier_form_submissions to authenticated',
          ),
        );
        // Must NEVER have a client INSERT policy on atelier_form_submissions.
        final formSection = migration.substring(
          migration.indexOf(
            'create table if not exists public.atelier_form_submissions',
          ),
          migration.indexOf(
            'alter table public.project_publishing_destinations',
          ),
        );
        expect(formSection, isNot(contains('for insert')));
        expect(formSection, contains('for select to authenticated'));
        expect(formSection, contains('for update to authenticated'));
        expect(formSection, contains('for delete to authenticated'));
        expect(formSection, contains('prevent_atelier_form_submission_tamper'));
      },
    );

    test(
      'enforces non-anonymous auth, init-plan auth.uid(), and project helper RLS everywhere',
      () {
        expect(
          migration,
          contains(
            'alter table public.cms_collections enable row level security',
          ),
        );
        expect(
          migration,
          contains('alter table public.cms_items enable row level security'),
        );
        expect(
          migration,
          contains('revoke all on public.cms_collections from public, anon'),
        );
        expect(
          migration,
          contains('revoke all on public.cms_items from public, anon'),
        );
        expect(migration, contains('public.is_non_anonymous_user()'));
        expect(migration, contains('(select auth.uid())'));
        expect(migration, contains('public.can_read_project(project_id)'));
        expect(migration, contains('public.can_edit_project(project_id)'));
        expect(migration, isNot(contains('to anon')));
      },
    );

    test(
      'adds custom domain and hosting provider columns to project_publishing_destinations',
      () {
        expect(
          migration,
          contains('alter table public.project_publishing_destinations'),
        );
        expect(
          migration,
          contains('add column if not exists custom_domain text'),
        );
        expect(
          migration,
          contains('add column if not exists domain_verification_token text'),
        );
        expect(migration, contains('add column if not exists deploy_url text'));
        expect(
          migration,
          contains('add column if not exists hosting_provider text'),
        );
        expect(
          migration,
          contains('project_publishing_destinations_custom_domain_uidx'),
        );
        expect(migration, contains("notify pgrst, 'reload schema'"));
      },
    );
  });

  group('form-submit Edge Function security contract', () {
    test('enforces strict CORS, POST-only method, and 64 KB body cap', () {
      expect(formSubmitFn, contains('resolveAllowedCorsOrigin'));
      expect(formSubmitFn, contains('ALLOWED_ORIGINS'));
      expect(formSubmitFn, contains('entry !== "*"'));
      expect(formSubmitFn, contains('ORIGIN_NOT_ALLOWED'));
      expect(formSubmitFn, contains('request.method !== "POST"'));
      expect(formSubmitFn, contains('METHOD_NOT_ALLOWED'));
      expect(formSubmitFn, contains('const MAX_BODY_BYTES = 64 * 1024'));
      expect(formSubmitFn, contains('PAYLOAD_TOO_LARGE'));
    });

    test(
      'implements _varian_hp honeypot, sliding-window rate limiter, and SHA-256 IP hashing',
      () {
        expect(formSubmitFn, contains('const HONEYPOT_FIELD = "_varian_hp"'));
        expect(formSubmitFn, contains('honeypotValue.length > 0'));
        expect(formSubmitFn, contains('checkSlidingWindowRateLimit'));
        expect(formSubmitFn, contains('RATE_LIMITED'));
        expect(formSubmitFn, contains('retry-after'));
        expect(formSubmitFn, contains('hashClientIp'));
        expect(formSubmitFn, contains('"SHA-256"'));
        expect(formSubmitFn, contains('ip_hash: ipHash'));
        expect(formSubmitFn, contains('.from("atelier_form_submissions")'));
        expect(formSubmitFn, contains('SUPABASE_SERVICE_ROLE_KEY'));
      },
    );

    test(
      'implements HMAC-SHA256 webhook signing and SSRF host/DNS protection',
      () {
        expect(formSubmitFn, contains('signWebhookPayload'));
        expect(formSubmitFn, contains('name: "HMAC", hash: "SHA-256"'));
        expect(formSubmitFn, contains('x-varian-signature'));
        expect(formSubmitFn, contains('x-varian-timestamp'));
        expect(formSubmitFn, contains('assertSafeWebhookUrl'));
        expect(formSubmitFn, contains('parsed.protocol !== "https:"'));
        expect(formSubmitFn, contains('isPrivateIp'));
        expect(formSubmitFn, contains('BLOCKED_WEBHOOK_HOST'));
        expect(formSubmitFn, contains('Deno.resolveDns'));
        expect(formSubmitFn, contains('redirect: "manual"'));
      },
    );
  });
}
