import { constantTimeEqual } from "../workspace-retention/helpers.ts";

export const attachmentMaxBytes = 25 * 1024 * 1024;

const mimePattern = /^[a-z0-9][a-z0-9.+_-]{0,63}\/[a-z0-9][a-z0-9.+_-]{0,63}$/;

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export function resolveAllowedOrigin(
  origin: string | null,
  configuredOrigins: string | undefined,
): string | null {
  if (origin === null) return null;
  let parsed: URL;
  try {
    parsed = new URL(origin);
  } catch {
    return null;
  }
  if ((parsed.protocol !== 'https:' && parsed.protocol !== 'http:') ||
      parsed.origin !== origin || parsed.username.length > 0 ||
      parsed.password.length > 0) {
    return null;
  }
  const allowlist = (configuredOrigins ?? '').split(',').map((value) => value.trim());
  return allowlist.includes(origin) && !allowlist.includes('*') ? origin : null;
}

export function isAuthorizedWorkerRequest(
  request: Request,
  secret: string,
): boolean {
  const configuredSecret = secret.trim();
  const providedSecret = request.headers
    .get("x-notes-attachment-worker-secret")?.trim() ?? "";
  return configuredSecret.length >= 16 &&
    constantTimeEqual(providedSecret, configuredSecret);
}

export function attachmentPath(
  ownerId: string,
  projectId: string | null,
  attachmentId: string,
): string {
  if (!uuidPattern.test(ownerId) || !uuidPattern.test(attachmentId)) {
    throw new Error("Attachment path identity is invalid.");
  }
  if (projectId === null) return `private/${ownerId.toLowerCase()}/${attachmentId.toLowerCase()}`;
  if (projectId.length === 0 || projectId.includes("\0")) {
    throw new Error("Attachment project scope is invalid.");
  }
  const projectSegment = Array.from(new TextEncoder().encode(projectId), (byte) =>
    byte.toString(16).padStart(2, "0")
  ).join("");
  return `project/${projectSegment}/${attachmentId.toLowerCase()}`;
}

export function attachmentSignatureMatches(
  bytes: Uint8Array,
  mimeType: string,
): boolean {
  if (bytes.length === 0 || bytes.length > attachmentMaxBytes) return false;
  const mime = mimeType.trim().toLowerCase();
  if (!mimePattern.test(mime) || mime.length > 127) return false;

  switch (mime) {
    case "image/png":
      return startsWith(bytes, [137, 80, 78, 71, 13, 10, 26, 10]);
    case "image/jpeg":
      return startsWith(bytes, [255, 216, 255]);
    case "image/gif":
      return startsWithAscii(bytes, "GIF87a") ||
        startsWithAscii(bytes, "GIF89a");
    case "image/webp":
      return startsWithAscii(bytes, "RIFF") &&
        startsWithAscii(bytes, "WEBP", 8);
    case "image/bmp":
      return startsWithAscii(bytes, "BM");
    case "image/svg+xml":
      return containsAscii(bytes, "<svg");
    case "application/pdf":
      return startsWithAscii(bytes, "%PDF-");
    case "application/zip":
    case "application/vnd.openxmlformats-officedocument.wordprocessingml.document":
    case "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet":
    case "application/vnd.openxmlformats-officedocument.presentationml.presentation":
      return startsWith(bytes, [80, 75, 3, 4]) || startsWith(bytes, [80, 75, 5, 6]);
    case "model/gltf-binary":
      return startsWithAscii(bytes, "glTF");
    case "video/mp4":
    case "video/quicktime":
    case "audio/mp4":
      return startsWithAscii(bytes, "ftyp", 4);
    case "video/webm":
    case "video/x-matroska":
      return startsWith(bytes, [26, 69, 223, 163]);
    case "audio/wav":
      return startsWithAscii(bytes, "RIFF") && startsWithAscii(bytes, "WAVE", 8);
    case "audio/flac":
      return startsWithAscii(bytes, "fLaC");
    case "audio/ogg":
      return startsWithAscii(bytes, "OggS");
    case "audio/mpeg":
      return startsWithAscii(bytes, "ID3") ||
        (bytes.length >= 2 && bytes[0] === 255 && (bytes[1] & 224) === 224);
    case "audio/aac":
      return bytes.length >= 2 && bytes[0] === 255 && (bytes[1] & 246) === 240;
  }
  return !looksLikeCorruptedPngHeader(bytes);
}

export function detectAttachmentMimeType(
  bytes: Uint8Array,
  originalName?: string,
): string | null {
  if (bytes.length === 0 || bytes.length > attachmentMaxBytes) return null;
  if (looksLikeCorruptedPngHeader(bytes)) return null;

  const ext = fileExtension(originalName);
  const strictByExtension: Record<string, string> = {
    png: "image/png",
    jpg: "image/jpeg",
    jpeg: "image/jpeg",
    gif: "image/gif",
    webp: "image/webp",
    bmp: "image/bmp",
    pdf: "application/pdf",
    svg: "image/svg+xml",
    wav: "audio/wav",
    ogg: "audio/ogg",
    flac: "audio/flac",
    webm: "video/webm",
    glb: "model/gltf-binary",
  };
  if (ext in strictByExtension && !attachmentSignatureMatches(bytes, strictByExtension[ext])) {
    return null;
  }

  for (const mimeType of [
    "image/png",
    "image/jpeg",
    "image/gif",
    "image/webp",
    "image/bmp",
    "application/pdf",
    "model/gltf-binary",
    "video/webm",
    "audio/wav",
    "audio/flac",
    "audio/ogg",
  ]) {
    if (attachmentSignatureMatches(bytes, mimeType)) return mimeType;
  }

  if (attachmentSignatureMatches(bytes, "video/mp4")) {
    if (ext === "mov") return "video/quicktime";
    if (ext === "m4a") return "audio/mp4";
    return "video/mp4";
  }
  if (attachmentSignatureMatches(bytes, "audio/mpeg")) return "audio/mpeg";
  if (attachmentSignatureMatches(bytes, "audio/aac")) return "audio/aac";
  if (attachmentSignatureMatches(bytes, "application/zip")) {
    if (ext === "docx") return "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
    if (ext === "xlsx") return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
    if (ext === "pptx") return "application/vnd.openxmlformats-officedocument.presentationml.presentation";
    return "application/zip";
  }
  if (attachmentSignatureMatches(bytes, "image/svg+xml")) return "image/svg+xml";

  if (looksLikeUtf8Text(bytes)) {
    if (ext === "md" || ext === "markdown") return "text/markdown";
    if (ext === "json") return "application/json";
    if (ext === "yaml" || ext === "yml") return "application/yaml";
    if (ext === "csv") return "text/csv";
    if (ext === "xml") return "application/xml";
    if (ext === "html" || ext === "htm") return "text/html";
    return "text/plain";
  }
  return "application/octet-stream";
}

export async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const digest = new Uint8Array(
    await crypto.subtle.digest("SHA-256", bytes.slice().buffer as ArrayBuffer),
  );
  return Array.from(digest, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function startsWith(bytes: Uint8Array, prefix: number[], offset = 0): boolean {
  return bytes.length >= offset + prefix.length &&
    prefix.every((byte, index) => bytes[offset + index] === byte);
}

function startsWithAscii(
  bytes: Uint8Array,
  value: string,
  offset = 0,
): boolean {
  return startsWith(bytes, Array.from(value, (character) => character.charCodeAt(0)), offset);
}

function containsAscii(bytes: Uint8Array, value: string): boolean {
  const needle = value.toLowerCase();
  const sample = new TextDecoder("utf-8", { fatal: false })
    .decode(bytes.subarray(0, Math.min(bytes.length, 1024)))
    .toLowerCase();
  return sample.includes(needle);
}

function looksLikeCorruptedPngHeader(bytes: Uint8Array): boolean {
  return bytes.length >= 4 &&
    bytes[0] === 137 &&
    bytes[1] === 80 &&
    bytes[2] === 78 &&
    bytes[3] === 71 &&
    !startsWith(bytes, [137, 80, 78, 71, 13, 10, 26, 10]);
}

function looksLikeUtf8Text(bytes: Uint8Array): boolean {
  const sample = bytes.subarray(0, Math.min(bytes.length, 4096));
  for (let i = 0; i < sample.length; i++) {
    if (sample[i] === 0) return false;
  }
  try {
    new TextDecoder("utf-8", { fatal: true }).decode(sample);
    return true;
  } catch {
    return false;
  }
}

function fileExtension(name?: string): string {
  if (!name) return "";
  const trimmed = name.trim();
  const dot = trimmed.lastIndexOf(".");
  if (dot < 0 || dot === trimmed.length - 1) return "";
  return trimmed.slice(dot + 1).toLowerCase();
}
