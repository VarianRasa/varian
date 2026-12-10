const loopbackHosts = new Set(['127.0.0.1', 'localhost']);

export function resolveLocalE2EBaseUrl({ baseUrl, port }) {
  const portText = String(port ?? '');
  const parsedPort = Number(portText);
  if (
    !/^\d+$/.test(portText) ||
    !Number.isInteger(parsedPort) ||
    parsedPort < 1 ||
    parsedPort > 65_535
  ) {
    throw new Error('E2E_WEB_PORT must be a valid TCP port.');
  }

  let parsedUrl;
  try {
    parsedUrl = new URL(baseUrl ?? `http://127.0.0.1:${parsedPort}/`);
  } catch {
    throw new Error('Refusing E2E app URL: expected a local loopback URL.');
  }

  if (
    parsedUrl.protocol !== 'http:' ||
    !loopbackHosts.has(parsedUrl.hostname) ||
    parsedUrl.port !== String(parsedPort) ||
    parsedUrl.username ||
    parsedUrl.password ||
    parsedUrl.pathname !== '/' ||
    parsedUrl.search ||
    parsedUrl.hash
  ) {
    throw new Error('Refusing E2E app URL: expected a local loopback URL.');
  }

  return `http://127.0.0.1:${parsedPort}`;
}
