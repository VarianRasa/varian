import { createClient, type SupabaseClient } from "jsr:@supabase/supabase-js@2";

const MAX_BODY_BYTES = 64 * 1024; // 64 KB hard cap
const MAX_PAYLOAD_KEYS = 64;
const MAX_FIELD_VALUE_CHARS = 4096;
const RATE_LIMIT_WINDOW_MS = 60_000;
const RATE_LIMIT_MAX_REQUESTS = 15;
const MAX_RATE_BUCKETS = 2_000;
const WEBHOOK_TIMEOUT_MS = 5_000;
const HONEYPOT_FIELD = "_varian_hp";

type FormSubmitDependencies = {
  fetcher: typeof fetch;
  resolveDns: (hostname: string, type: "A" | "AAAA") => Promise<string[]>;
  now: () => number;
  createServiceClient: () => SupabaseClient;
};

const defaultDependencies: FormSubmitDependencies = {
  fetcher: fetch,
  resolveDns: (hostname, type) => Deno.resolveDns(hostname, type),
  now: () => Date.now(),
  createServiceClient: buildServiceClient,
};

let dependencies: FormSubmitDependencies = defaultDependencies;

export function setFormSubmitDependenciesForTests(
  overrides: Partial<FormSubmitDependencies> | null,
) {
  dependencies = overrides === null
    ? defaultDependencies
    : { ...defaultDependencies, ...overrides };
}

// Sliding-window rate limit buckets keyed by "<ipHash>:<projectId>".
const slidingWindowBuckets = new Map<string, number[]>();

export function resetRateLimitForTests() {
  slidingWindowBuckets.clear();
}

class HttpError extends Error {
  readonly status: number;
  readonly code: string;
  readonly headers: Record<string, string>;

  constructor(
    status: number,
    code: string,
    message: string,
    headers: Record<string, string> = {},
  ) {
    super(message);
    this.name = "HttpError";
    this.status = status;
    this.code = code;
    this.headers = headers;
  }
}

export function resolveAllowedCorsOrigin(
  origin: string | null,
  configuredOriginsValue: string | undefined,
): string | null {
  if (origin === null) return null;
  const trimmedOrigin = origin.trim();
  if (trimmedOrigin.length === 0) return null;
  if (isLocalDevelopmentOrigin(trimmedOrigin)) return trimmedOrigin;

  const configured = (configuredOriginsValue ?? "")
    .split(",")
    .map((entry) => entry.trim())
    .filter((entry) => entry.length > 0 && entry !== "*");

  if (configured.length === 0) return null;
  return configured.includes(trimmedOrigin) ? trimmedOrigin : null;
}

function isLocalDevelopmentOrigin(origin: string): boolean {
  try {
    const parsed = new URL(origin);
    const hostname = parsed.hostname.replace(/^\[|\]$/g, "");
    return (
      parsed.origin === origin &&
      parsed.protocol === "http:" &&
      ["localhost", "127.0.0.1", "::1"].includes(hostname)
    );
  } catch {
    return false;
  }
}

function parseHttpsOrigin(rawUrl: string | null | undefined): string | null {
  if (!rawUrl) return null;
  const trimmed = rawUrl.trim();
  if (trimmed.length === 0) return null;
  try {
    const parsed = new URL(trimmed);
    if (
      parsed.protocol !== "https:" ||
      parsed.username ||
      parsed.password ||
      parsed.hostname.length === 0
    ) {
      return null;
    }
    return parsed.origin.toLowerCase();
  } catch {
    return null;
  }
}

export async function isRegisteredDestinationOrigin(
  origin: string,
  projectId: string | null,
): Promise<boolean> {
  const normalizedOrigin = parseHttpsOrigin(origin);
  if (normalizedOrigin === null || normalizedOrigin !== origin.trim().toLowerCase()) {
    return false;
  }
  const hostname = new URL(normalizedOrigin).hostname.toLowerCase();

  let supabase: SupabaseClient;
  try {
    supabase = dependencies.createServiceClient();
  } catch {
    return false;
  }

  // 1. Exact custom_domain match (fast indexed lookup).
  let domainQuery = supabase
    .from("project_publishing_destinations")
    .select("project_id, custom_domain")
    .ilike("custom_domain", hostname)
    .limit(1);
  if (projectId !== null) {
    domainQuery = domainQuery.eq("project_id", projectId);
  }
  const domainRes = await domainQuery;
  if (
    domainRes.error === null &&
    Array.isArray(domainRes.data) &&
    domainRes.data.length > 0
  ) {
    return true;
  }

  // 2. Registered deploy_url origin match (handles Cloudflare Pages / Vercel URLs).
  let deployQuery = supabase
    .from("project_publishing_destinations")
    .select("project_id, deploy_url")
    .ilike("deploy_url", `${normalizedOrigin}%`)
    .limit(20);
  if (projectId !== null) {
    deployQuery = deployQuery.eq("project_id", projectId);
  }
  const deployRes = await deployQuery;
  if (deployRes.error === null && Array.isArray(deployRes.data)) {
    for (const row of deployRes.data) {
      const candidate = typeof row.deploy_url === "string"
        ? parseHttpsOrigin(row.deploy_url)
        : null;
      if (candidate === normalizedOrigin) {
        return true;
      }
    }
  }
  return false;
}

export async function handleFormSubmit(request: Request): Promise<Response> {
  const origin = request.headers.get("origin");
  const staticAllowedOrigin = resolveAllowedCorsOrigin(
    origin,
    Deno.env.get("ALLOWED_ORIGINS"),
  );
  let allowedOrigin = staticAllowedOrigin;

  try {
    if (request.method === "OPTIONS") {
      if (origin !== null && allowedOrigin === null) {
        const registered = await isRegisteredDestinationOrigin(origin, null);
        if (registered) {
          allowedOrigin = origin.trim();
        }
      }
      if (origin !== null && allowedOrigin === null) {
        throw new HttpError(
          403,
          "ORIGIN_NOT_ALLOWED",
          "Origin is not permitted to submit forms to this endpoint.",
        );
      }
      return createJsonResponse(null, 204, allowedOrigin);
    }

    if (request.method !== "POST") {
      if (origin !== null && allowedOrigin === null) {
        throw new HttpError(
          403,
          "ORIGIN_NOT_ALLOWED",
          "Origin is not permitted to submit forms to this endpoint.",
        );
      }
      throw new HttpError(
        405,
        "METHOD_NOT_ALLOWED",
        "Only POST requests are supported.",
        { allow: "POST, OPTIONS" },
      );
    }

    const rawBytes = await readLimitedRequestBytes(request, MAX_BODY_BYTES);
    const parsed = parseSubmissionBody(
      rawBytes,
      request.headers.get("content-type") ?? "",
    );

    const projectId = normalizeIdentifier(parsed.project_id, 128);
    if (origin !== null && allowedOrigin === null) {
      if (projectId !== null) {
        const registeredForProject = await isRegisteredDestinationOrigin(
          origin,
          projectId,
        );
        if (registeredForProject) {
          allowedOrigin = origin.trim();
        }
      }
      if (allowedOrigin === null) {
        throw new HttpError(
          403,
          "ORIGIN_NOT_ALLOWED",
          "Origin is not permitted to submit forms to this endpoint.",
        );
      }
    }

    if (projectId === null) {
      throw new HttpError(
        400,
        "INVALID_PROJECT_ID",
        "A valid project_id is required.",
      );
    }

    const pageId = normalizeOptionalString(parsed.page_id, 128);
    const formName = normalizeFormName(parsed.form_name);
    if (formName === null) {
      throw new HttpError(
        400,
        "INVALID_FORM_NAME",
        "A valid form_name (1-120 characters) is required.",
      );
    }

    // Silent honeypot reject: bots get a 200 OK without touching DB or webhooks.
    const honeypotValue = typeof parsed[HONEYPOT_FIELD] === "string"
      ? parsed[HONEYPOT_FIELD].trim()
      : "";
    if (honeypotValue.length > 0) {
      return createJsonResponse(
        { ok: true, accepted: true },
        200,
        allowedOrigin,
      );
    }

    const clientIp = extractClientIp(request);
    const ipHash = await hashClientIp(
      clientIp,
      Deno.env.get("FORM_IP_HASH_SALT") ?? "",
    );

    checkSlidingWindowRateLimit(
      `${ipHash}:${projectId}`,
      dependencies.now(),
    );

    const sanitizedPayload = sanitizeSubmissionPayload(parsed);

    const supabase = dependencies.createServiceClient();
    const { data, error } = await supabase
      .from("atelier_form_submissions")
      .insert({
        project_id: projectId,
        page_id: pageId,
        form_name: formName,
        payload_json: sanitizedPayload,
        ip_hash: ipHash,
        status: "new",
      })
      .select("id, created_at")
      .single();

    if (error !== null || data === null) {
      throw new HttpError(
        502,
        "STORAGE_ERROR",
        "Unable to persist form submission.",
      );
    }

    // Optional HMAC-SHA256 signed webhook forwarding (server-configured only).
    const webhookUrl = Deno.env.get("FORM_WEBHOOK_URL")?.trim() ?? "";
    const webhookSecret = Deno.env.get("FORM_WEBHOOK_SECRET")?.trim() ?? "";
    if (webhookUrl.length > 0 && webhookSecret.length >= 16) {
      await forwardSignedWebhook({
        webhookUrl,
        webhookSecret,
        submissionId: String(data.id),
        projectId,
        pageId,
        formName,
        payload: sanitizedPayload,
        createdAt: String(data.created_at),
      });
    }

    return createJsonResponse(
      {
        ok: true,
        id: data.id,
        createdAt: data.created_at,
      },
      201,
      allowedOrigin,
    );
  } catch (error) {
    if (error instanceof HttpError) {
      return createJsonResponse(
        { error: { code: error.code, message: error.message } },
        error.status,
        allowedOrigin,
        error.headers,
        origin === null || allowedOrigin !== null,
      );
    }
    return createJsonResponse(
      {
        error: {
          code: "INTERNAL_ERROR",
          message: "Form submission service is temporarily unavailable.",
        },
      },
      500,
      allowedOrigin,
      {},
      origin === null || allowedOrigin !== null,
    );
  }
}

if (import.meta.main) {
  Deno.serve(handleFormSubmit);
}

function buildServiceClient(): SupabaseClient {
  const url = Deno.env.get("SUPABASE_URL")?.trim().replace(/\/+$/, "");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ??
    Deno.env.get("SUPABASE_SECRET_KEY")?.trim();
  if (!url || !serviceRoleKey) {
    throw new HttpError(
      500,
      "CONFIGURATION_ERROR",
      "Form backend is not configured.",
    );
  }
  return createClient(url, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

async function readLimitedRequestBytes(
  request: Request,
  maxBytes: number,
): Promise<Uint8Array> {
  const declaredLength = Number(request.headers.get("content-length") ?? "0");
  if (Number.isFinite(declaredLength) && declaredLength > maxBytes) {
    throw new HttpError(
      413,
      "PAYLOAD_TOO_LARGE",
      "Form submission exceeds the 64 KB size limit.",
    );
  }

  const body = request.body;
  if (body === null) return new Uint8Array();

  const reader = body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const result = await reader.read();
      if (result.done) break;
      total += result.value.byteLength;
      if (total > maxBytes) {
        await reader.cancel().catch(() => {});
        throw new HttpError(
          413,
          "PAYLOAD_TOO_LARGE",
          "Form submission exceeds the 64 KB size limit.",
        );
      }
      chunks.push(result.value);
    }
  } finally {
    reader.releaseLock();
  }

  const output = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    output.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return output;
}

function parseSubmissionBody(
  bytes: Uint8Array,
  contentType: string,
): Record<string, unknown> {
  const text = new TextDecoder().decode(bytes).trim();
  if (text.length === 0) {
    throw new HttpError(400, "EMPTY_BODY", "Form submission body is empty.");
  }

  const normalizedType = contentType.toLowerCase();
  if (normalizedType.includes("application/x-www-form-urlencoded")) {
    const params = new URLSearchParams(text);
    const output: Record<string, unknown> = {};
    for (const [key, value] of params.entries()) {
      output[key] = value;
    }
    return output;
  }

  let decoded: unknown;
  try {
    decoded = JSON.parse(text);
  } catch {
    throw new HttpError(
      400,
      "INVALID_JSON",
      "Form submission payload must be valid JSON or URL-encoded form data.",
    );
  }
  if (
    typeof decoded !== "object" ||
    decoded === null ||
    Array.isArray(decoded)
  ) {
    throw new HttpError(
      400,
      "INVALID_PAYLOAD",
      "Form submission payload must be a JSON object.",
    );
  }
  return decoded as Record<string, unknown>;
}

function normalizeIdentifier(value: unknown, maxLen: number): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  if (trimmed.length === 0 || trimmed.length > maxLen) return null;
  if (!/^[A-Za-z0-9][A-Za-z0-9_.:-]*$/.test(trimmed)) return null;
  return trimmed;
}

function normalizeOptionalString(value: unknown, maxLen: number): string {
  if (typeof value !== "string") return "";
  const cleaned = value.replace(/[\x00-\x1f\x7f]/g, "").trim();
  return cleaned.slice(0, maxLen);
}

function normalizeFormName(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const cleaned = value.replace(/[\x00-\x1f\x7f]/g, "").trim();
  if (cleaned.length < 1 || cleaned.length > 120) return null;
  return cleaned;
}

function sanitizeSubmissionPayload(
  raw: Record<string, unknown>,
): Record<string, string | number | boolean | null> {
  const nested =
    typeof raw.payload === "object" &&
      raw.payload !== null &&
      !Array.isArray(raw.payload)
      ? (raw.payload as Record<string, unknown>)
      : raw;

  const reservedKeys = new Set([
    HONEYPOT_FIELD,
    "project_id",
    "page_id",
    "form_name",
    "webhook_url",
  ]);
  const result: Record<string, string | number | boolean | null> = {};
  let count = 0;

  for (const [rawKey, rawValue] of Object.entries(nested)) {
    if (count >= MAX_PAYLOAD_KEYS) break;
    const key = rawKey.replace(/[\x00-\x1f\x7f]/g, "").trim();
    if (key.length === 0 || key.length > 64 || reservedKeys.has(key)) continue;

    if (rawValue === null || rawValue === undefined) {
      result[key] = null;
      count += 1;
    } else if (typeof rawValue === "boolean") {
      result[key] = rawValue;
      count += 1;
    } else if (typeof rawValue === "number" && Number.isFinite(rawValue)) {
      result[key] = rawValue;
      count += 1;
    } else if (typeof rawValue === "string") {
      result[key] = rawValue
        .replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g, "")
        .slice(0, MAX_FIELD_VALUE_CHARS);
      count += 1;
    } else {
      result[key] = JSON.stringify(rawValue).slice(0, MAX_FIELD_VALUE_CHARS);
      count += 1;
    }
  }
  return result;
}

function extractClientIp(request: Request): string {
  const cfIp = request.headers.get("cf-connecting-ip")?.trim();
  if (cfIp) return cfIp;
  const xff = request.headers.get("x-forwarded-for")?.split(",")[0]?.trim();
  if (xff) return xff;
  const realIp = request.headers.get("x-real-ip")?.trim();
  if (realIp) return realIp;
  return "unknown";
}

export async function hashClientIp(
  rawIp: string,
  salt = "",
): Promise<string> {
  const input = `${salt}:${rawIp.trim()}`;
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(input),
  );
  return Array.from(
    new Uint8Array(digest),
    (byte) => byte.toString(16).padStart(2, "0"),
  ).join("");
}

export function checkSlidingWindowRateLimit(
  bucketKey: string,
  nowMs: number,
  windowMs = RATE_LIMIT_WINDOW_MS,
  maxRequests = RATE_LIMIT_MAX_REQUESTS,
) {
  const cutoff = nowMs - windowMs;
  const existing = slidingWindowBuckets.get(bucketKey) ?? [];
  const active = existing.filter((ts) => ts > cutoff);

  if (active.length >= maxRequests) {
    const oldest = active[0] ?? nowMs;
    const retryAfterSec = Math.max(
      1,
      Math.ceil((oldest + windowMs - nowMs) / 1000),
    );
    slidingWindowBuckets.set(bucketKey, active);
    throw new HttpError(
      429,
      "RATE_LIMITED",
      "Too many form submissions. Please try again later.",
      { "retry-after": String(retryAfterSec) },
    );
  }

  active.push(nowMs);
  if (
    !slidingWindowBuckets.has(bucketKey) &&
    slidingWindowBuckets.size >= MAX_RATE_BUCKETS
  ) {
    const oldestKey = slidingWindowBuckets.keys().next().value;
    if (oldestKey !== undefined) slidingWindowBuckets.delete(oldestKey);
  }
  slidingWindowBuckets.set(bucketKey, active);
}

export async function signWebhookPayload(
  secret: string,
  timestampSec: number,
  rawBody: string,
): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const message = `${timestampSec}.${rawBody}`;
  const signature = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(message),
  );
  const hex = Array.from(
    new Uint8Array(signature),
    (byte) => byte.toString(16).padStart(2, "0"),
  ).join("");
  return `t=${timestampSec},v1=${hex}`;
}

export async function assertSafeWebhookUrl(rawUrl: string): Promise<URL> {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl.trim());
  } catch {
    throw new HttpError(400, "INVALID_WEBHOOK_URL", "Webhook URL is invalid.");
  }

  if (parsed.protocol !== "https:") {
    throw new HttpError(
      400,
      "INSECURE_WEBHOOK_URL",
      "Webhook URL must use HTTPS.",
    );
  }
  if (parsed.username || parsed.password || parsed.hostname.length === 0) {
    throw new HttpError(
      400,
      "INVALID_WEBHOOK_URL",
      "Webhook URL must not contain credentials.",
    );
  }
  if (parsed.port && parsed.port !== "443") {
    throw new HttpError(
      400,
      "INVALID_WEBHOOK_PORT",
      "Webhook URL must use standard HTTPS port 443.",
    );
  }

  const hostname = parsed.hostname.toLowerCase().replace(/\.$/, "");
  if (
    hostname === "localhost" ||
    hostname.endsWith(".localhost") ||
    hostname.endsWith(".local") ||
    hostname.endsWith(".internal") ||
    isPrivateIp(hostname)
  ) {
    throw new HttpError(
      400,
      "BLOCKED_WEBHOOK_HOST",
      "Webhook destination host is not permitted.",
    );
  }

  if (isIpLiteral(hostname)) {
    return parsed;
  }

  const resolvedAddresses: string[] = [];
  for (const recordType of ["A", "AAAA"] as const) {
    try {
      const records = await dependencies.resolveDns(hostname, recordType);
      resolvedAddresses.push(...records);
    } catch {
      // Missing one record family is acceptable if the other family resolves safely.
    }
  }
  if (
    resolvedAddresses.length === 0 ||
    resolvedAddresses.some((addr) => isPrivateIp(addr))
  ) {
    throw new HttpError(
      400,
      "BLOCKED_WEBHOOK_HOST",
      "Webhook destination resolved to a private or non-routable address.",
    );
  }

  return parsed;
}

async function forwardSignedWebhook(params: {
  webhookUrl: string;
  webhookSecret: string;
  submissionId: string;
  projectId: string;
  pageId: string;
  formName: string;
  payload: Record<string, unknown>;
  createdAt: string;
}) {
  const safeUrl = await assertSafeWebhookUrl(params.webhookUrl);
  const timestampSec = Math.floor(dependencies.now() / 1000);
  const bodyText = JSON.stringify({
    event: "atelier.form.submitted",
    submissionId: params.submissionId,
    projectId: params.projectId,
    pageId: params.pageId,
    formName: params.formName,
    payload: params.payload,
    createdAt: params.createdAt,
  });
  const signature = await signWebhookPayload(
    params.webhookSecret,
    timestampSec,
    bodyText,
  );

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), WEBHOOK_TIMEOUT_MS);
  try {
    const response = await dependencies.fetcher(safeUrl, {
      method: "POST",
      redirect: "manual",
      signal: controller.signal,
      headers: {
        "content-type": "application/json; charset=utf-8",
        "user-agent": "Varian Atelier Forms/1.0",
        "x-varian-timestamp": String(timestampSec),
        "x-varian-signature": signature,
      },
      body: bodyText,
    });
    await response.body?.cancel();
  } catch {
    // Non-blocking best-effort webhook delivery after durable DB persistence.
  } finally {
    clearTimeout(timer);
  }
}

export function isIpLiteral(value: string): boolean {
  return parseIpv4(value) !== null || expandIpv6(value) !== null;
}

export function isPrivateIp(value: string): boolean {
  const ipv4 = parseIpv4(value);
  if (ipv4 !== null) {
    const [a, b, c] = ipv4;
    return (
      a === 0 ||
      a === 10 ||
      a === 127 ||
      (a === 100 && b >= 64 && b <= 127) ||
      (a === 169 && b === 254) ||
      (a === 172 && b >= 16 && b <= 31) ||
      (a === 192 && (b === 0 || b === 168)) ||
      (a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100))) ||
      (a === 203 && b === 0 && c === 113) ||
      a >= 224
    );
  }

  const groups = expandIpv6(value);
  if (groups === null) return value.includes(":");
  const values = groups.map((group) => parseInt(group, 16));

  if (
    values.slice(0, 5).every((group) => group === 0) &&
    values[5] === 0xffff
  ) {
    const mappedIpv4 = [
      values[6] >> 8,
      values[6] & 0xff,
      values[7] >> 8,
      values[7] & 0xff,
    ].join(".");
    return isPrivateIp(mappedIpv4);
  }

  return (
    values.slice(0, 6).every((group) => group === 0) ||
    (values[0] === 0x64 && values[1] === 0xff9b) ||
    values[0] === 0x2002 ||
    (values[0] === 0x2001 && (values[1] === 0 || values[1] === 0xdb8)) ||
    (values[0] & 0xffc0) === 0xfe80 ||
    (values[0] & 0xfe00) === 0xfc00 ||
    (values[0] & 0xff00) === 0xff00
  );
}

function parseIpv4(value: string): number[] | null {
  const normalized = value.replace(/^\[|\]$/g, "");
  if (!/^\d{1,3}(\.\d{1,3}){3}$/.test(normalized)) return null;
  const octets = normalized.split(".").map(Number);
  return octets.every((octet) => octet >= 0 && octet <= 255) ? octets : null;
}

function expandIpv6(value: string): string[] | null {
  const normalized = value.replace(/^\[|\]$/g, "").toLowerCase();
  if (!normalized.includes(":") || !/^[0-9a-f:]+$/.test(normalized)) {
    return null;
  }
  if (normalized.includes("::")) {
    if (normalized.indexOf("::") !== normalized.lastIndexOf("::")) return null;
    const [leftValue, rightValue] = normalized.split("::");
    const left = leftValue ? leftValue.split(":") : [];
    const right = rightValue ? rightValue.split(":") : [];
    const missing = 8 - left.length - right.length;
    if (missing < 1) return null;
    return [
      ...left,
      ...Array.from({ length: missing }, () => "0"),
      ...right,
    ];
  }
  const groups = normalized.split(":");
  return groups.length === 8 ? groups : null;
}

function createJsonResponse(
  payload: unknown,
  status: number,
  allowedOrigin: string | null,
  extraHeaders: Record<string, string> = {},
  allowCors = true,
): Response {
  const headers = new Headers({
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
    ...extraHeaders,
  });
  if (allowCors && allowedOrigin !== null) {
    headers.set("access-control-allow-origin", allowedOrigin);
    headers.set("vary", "Origin");
  }
  headers.set("access-control-allow-methods", "POST, OPTIONS");
  headers.set(
    "access-control-allow-headers",
    "content-type, accept, x-requested-with",
  );
  if (payload !== null) {
    headers.set("content-type", "application/json; charset=utf-8");
  }
  return new Response(payload === null ? null : JSON.stringify(payload), {
    status,
    headers,
  });
}
