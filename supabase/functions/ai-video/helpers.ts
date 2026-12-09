export type JsonObject = Record<string, unknown>;
export type VideoDuration = "5" | "10";
export type AspectRatio = "16:9" | "9:16" | "1:1";

export type CreateInput = {
  capability: string;
  prompt: string;
  source: string;
  duration: VideoDuration;
  aspectRatio: AspectRatio;
  negativePrompt?: string;
  cameraMotion?: string;
};

export type GradioStreamErrorKind = "provider" | "invalid";

export class GradioStreamError extends Error {
  readonly kind: GradioStreamErrorKind;

  constructor(kind: GradioStreamErrorKind) {
    super(
      kind === "provider" ? "Gradio provider error" : "Invalid Gradio response",
    );
    this.kind = kind;
  }
}

export function isSupportedVideoCapability(value: string): boolean {
  return value === "imageToVideo";
}

export function buildGradioInput(input: CreateInput): unknown[] {
  const prompt = input.cameraMotion === undefined
    ? input.prompt
    : `${input.prompt}\nCamera motion: ${input.cameraMotion}`;
  return [
    { url: input.source },
    prompt,
    512,
    896,
    input.negativePrompt ?? "",
    2,
    1,
    4,
    42,
    true,
  ];
}

export function normalizeSpaceUrl(value: string | undefined): string {
  const raw = value?.trim() || "https://multimodalart-wan2-1-fast.hf.space";
  let url: URL;
  try {
    url = new URL(raw);
  } catch (_) {
    throw new Error("Invalid Hugging Face Space URL");
  }
  const hostname = url.hostname.toLowerCase();
  if (
    url.protocol !== "https:" || url.username || url.password ||
    url.search || url.hash || url.port ||
    (hostname !== "huggingface.co" &&
      !(hostname.endsWith(".hf.space") && hostname.length > ".hf.space".length))
  ) {
    throw new Error("Invalid Hugging Face Space URL");
  }
  return url.origin;
}

export function gradioApiUrl(spaceUrl: string, path: string): string {
  return `${normalizeSpaceUrl(spaceUrl)}/gradio_api${path}`;
}

export function parseGradioEventStream(
  body: string,
  spaceUrl: string,
): string {
  const space = new URL(normalizeSpaceUrl(spaceUrl));
  const events = body.replaceAll("\r\n", "\n").split("\n\n");
  for (const eventBlock of events) {
    let eventName = "message";
    const dataLines: string[] = [];
    for (const line of eventBlock.split("\n")) {
      if (line.startsWith("event:")) {
        eventName = line.slice("event:".length).trim();
      } else if (line.startsWith("data:")) {
        dataLines.push(line.slice("data:".length).trimStart());
      }
    }
    if (eventName === "error") {
      throw new GradioStreamError("provider");
    }
    if (eventName !== "complete") continue;

    let data: unknown;
    try {
      data = JSON.parse(dataLines.join("\n"));
    } catch (_) {
      throw new GradioStreamError("invalid");
    }
    if (!Array.isArray(data) || !isJsonObject(data[0])) {
      throw new GradioStreamError("invalid");
    }
    const video = data[0].video;
    if (!isJsonObject(video) || typeof video.url !== "string") {
      throw new GradioStreamError("invalid");
    }
    let videoUrl: URL;
    try {
      videoUrl = new URL(video.url);
    } catch (_) {
      throw new GradioStreamError("invalid");
    }
    if (
      videoUrl.protocol !== "https:" || videoUrl.username ||
      videoUrl.password ||
      videoUrl.hostname.toLowerCase() !== space.hostname ||
      videoUrl.port !== space.port
    ) {
      throw new GradioStreamError("invalid");
    }
    return videoUrl.toString();
  }
  throw new GradioStreamError("invalid");
}

function isJsonObject(value: unknown): value is JsonObject {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export class CreateRateLimitExceeded extends Error {
  constructor() {
    super("Too many video requests. Try again later.");
    this.name = "CreateRateLimitExceeded";
  }
}

type RateBucket = {
  startedAt: number;
  count: number;
};

// Per-subject and per-IP fixed-window limiter for the create action.
// Anonymous identities can be re-minted to reset the per-subject bucket,
// so the IP bucket (from cf-connecting-ip, assigned by the platform and
// not spoofable by clients) bounds total creates from one address
// regardless of identity. Both buckets are checked before either is
// charged, so a rejected request consumes no quota.
export class CreateRateLimiter {
  readonly windowMs: number;
  readonly subjectMax: number;
  readonly ipMax: number;
  readonly maxBuckets: number;
  private readonly buckets = new Map<string, RateBucket>();

  constructor(
    options: {
      windowMs?: number;
      subjectMax?: number;
      ipMax?: number;
      maxBuckets?: number;
    } = {},
  ) {
    this.windowMs = options.windowMs ?? 60_000;
    this.subjectMax = options.subjectMax ?? 5;
    this.ipMax = options.ipMax ?? 10;
    this.maxBuckets = options.maxBuckets ?? 10_000;
  }

  check(ownerSubject: string, clientIp: string | null, now: number = Date.now()): void {
    for (const [key, bucket] of this.buckets) {
      if (now - bucket.startedAt >= this.windowMs) {
        this.buckets.delete(key);
      }
    }
    const ip = clientIp?.trim() ?? "";
    const ipKey = ip.length > 0 ? `ip:${ip}` : null;
    const keys: Array<{ key: string; limit: number }> = [
      { key: ownerSubject, limit: this.subjectMax },
    ];
    if (ipKey !== null) {
      keys.push({ key: ipKey, limit: this.ipMax });
    }
    for (const { key, limit } of keys) {
      const existing = this.buckets.get(key);
      if (existing !== undefined && existing.count >= limit) {
        throw new CreateRateLimitExceeded();
      }
    }
    for (const { key } of keys) {
      if (!this.buckets.has(key) && this.buckets.size >= this.maxBuckets) {
        const oldest = this.buckets.keys().next().value;
        if (typeof oldest === "string") this.buckets.delete(oldest);
      }
      const existing = this.buckets.get(key);
      if (existing === undefined) {
        this.buckets.set(key, { startedAt: now, count: 1 });
      } else {
        existing.count += 1;
      }
    }
  }
}
