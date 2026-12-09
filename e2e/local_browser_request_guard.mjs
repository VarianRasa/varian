const loopbackHosts = new Set(['127.0.0.1', 'localhost', '[::1]']);
const approvedStaticOrigins = new Set([
  'https://cdn.jsdelivr.net',
  'https://www.gstatic.com',
  'https://fonts.gstatic.com',
]);

export function isAllowedBrowserRequestUrl(requestUrl) {
  try {
    const url = new URL(requestUrl);
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return false;
    return loopbackHosts.has(url.hostname) || approvedStaticOrigins.has(url.origin);
  } catch {
    return false;
  }
}
