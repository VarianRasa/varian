import { expect, test } from '@playwright/test';
import { isAllowedBrowserRequestUrl } from '../local_browser_request_guard.mjs';

const mailpitUrl = 'http://127.0.0.1:54333';
const blockedOriginsByContext = new WeakMap();

test.beforeEach(async ({ context }) => {
  const blockedOrigins = new Set();
  blockedOriginsByContext.set(context, blockedOrigins);
  await context.route('**/*', async (route) => {
    const requestUrl = route.request().url();
    if (isAllowedBrowserRequestUrl(requestUrl)) {
      await route.continue();
      return;
    }
    try {
      blockedOrigins.add(new URL(requestUrl).origin);
    } catch {
      blockedOrigins.add('[invalid URL]');
    }
    await route.abort('blockedbyclient');
  });
});

test.afterEach(async ({ context }) => {
  expect([...(blockedOriginsByContext.get(context) ?? [])].sort()).toEqual([]);
});

async function enableFlutterAccessibility(page) {
  const toggle = page.getByRole('button', { name: 'Enable accessibility' });
  await toggle.waitFor({ state: 'attached', timeout: 30_000 });
  await toggle.dispatchEvent('click');
}

async function confirmationLinkFor(request, email) {
  const inbox = await request.get(`${mailpitUrl}/api/v1/messages?limit=100`);
  if (!inbox.ok()) return null;

  const { messages = [] } = await inbox.json();
  const summary = messages.find((message) =>
    JSON.stringify(message).toLowerCase().includes(email.toLowerCase()),
  );
  if (!summary?.ID) return null;

  const response = await request.get(
    `${mailpitUrl}/api/v1/message/${encodeURIComponent(summary.ID)}`,
  );
  if (!response.ok()) return null;

  const message = await response.json();
  const body = [message.Text, message.HTML, message.text, message.html]
    .filter((part) => typeof part === 'string')
    .join('\n')
    .replaceAll('&amp;', '&');
  const links = body.match(/https?:\/\/[^\s"'<>]+/g) ?? [];
  return (
    links.find((candidate) => {
      try {
        const url = new URL(candidate);
        return (
          ['http://127.0.0.1:54331', 'http://localhost:54331'].includes(url.origin) &&
          url.pathname === '/auth/v1/verify' &&
          url.searchParams.get('type') === 'signup'
        );
      } catch {
        return false;
      }
    }) ?? null
  );
}

test('authenticates a disposable account and saves project edits through library navigation and reload', async ({
  page,
  request,
}) => {
  test.setTimeout(180_000);
  const unique = `${Date.now()}-${Math.random().toString(36).slice(2, 9)}`;
  const email = `varian-e2e-${unique}@example.test`;
  const password = `QaE2e-${unique}!`;
  const projectName = `E2E project ${unique}`;

  await page.goto('/auth');
  await enableFlutterAccessibility(page);
  await page.getByRole('button', { name: 'CREATE ACCOUNT', exact: true }).click({
    timeout: 15_000,
  });
  const emailField = page.getByRole('textbox', { name: 'Email', exact: true });
  const passwordField = page.getByRole('textbox', {
    name: 'Password',
    exact: true,
  });
  await expect(emailField).toHaveCount(1);
  await expect(passwordField).toHaveCount(1);
  await emailField.click();
  await emailField.fill(email);
  await passwordField.click();
  await passwordField.fill(password);
  await page.getByRole('button', { name: 'CREATE ACCOUNT', exact: true }).click();
  await expect(
    page
      .getByText('Account created. Check your email to confirm your account.', {
        exact: true,
      })
      .last(),
  ).toBeVisible();

  let confirmationLink = null;
  await expect
    .poll(
      async () => {
        confirmationLink = await confirmationLinkFor(request, email);
        return confirmationLink;
      },
      { timeout: 45_000, intervals: [250, 500, 1_000] },
    )
    .not.toBeNull();
  await page.goto(confirmationLink);
  await expect
    .poll(
      async () =>
        page.evaluate(() =>
          Object.keys(localStorage).some((key) =>
            /^sb-.*-auth-token$/i.test(key),
          ),
        ),
      { timeout: 30_000 },
    )
    .toBe(true);
  await page.goto('/library');
  await enableFlutterAccessibility(page);

  await page.setViewportSize({ width: 1440, height: 900 });
  await page.getByRole('button', { name: 'SKIP FOR NOW', exact: true }).click();
  await expect(page.getByText('All Spaces', { exact: true }).last()).toBeVisible();
  await expect(page.getByRole('switch', { name: 'Sign out' })).toBeVisible();
  await page.getByRole('button', { name: 'CREATE A NEW SPACE', exact: true }).first().click();
  // GoRouter 18 intentionally keeps imperative push routes out of the URL by
  // default. Assert the opened project UI, then reload the library and reopen
  // the named project to verify persistence without changing that behavior.
  await expect(page.getByRole('button', { name: 'Canvas workspace' })).toBeVisible();

  // Name the project in the library first so the subsequent document switch
  // can be followed by a deterministic reopen of this same project.
  await page.goto('/library');
  await enableFlutterAccessibility(page);
  await expect(page.getByText('All Spaces', { exact: true }).last()).toBeVisible();
  const untitledProject = page
    .getByRole('button', { name: /Open document / })
    .last();
  await expect(untitledProject).toBeVisible();
  // SpaceDeckCard reveals its overflow menu on hover/focus in desktop layouts.
  await untitledProject.hover();
  const projectActions = page.getByRole('button', { name: 'Project actions' }).last();
  await expect(projectActions).toBeVisible();
  await projectActions.click();
  await page.getByText('Rename', { exact: true }).click();
  const renameField = page.getByRole('textbox', { name: 'Document name' });
  await expect(renameField).toBeVisible();
  await renameField.fill(projectName);
  await page.getByRole('button', { name: 'SAVE', exact: true }).click();
  const createdProject = page.getByRole('button', {
    name: new RegExp(`Open document ${projectName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`),
  }).last();
  await expect(createdProject).toBeVisible();
  await createdProject.click();
  await expect(page.getByRole('button', { name: 'Canvas workspace' })).toBeVisible();
  const originalProjectUrl = page.url();

  const canvasNodeText = `E2E canvas node ${unique}`;
  const formula = `${Date.now() % 100_000} + 7`;
  await page.getByRole('switch', { name: 'Tools & Search (+)' }).click({
    timeout: 15_000,
  });
  await expect(
    page.getByRole('button', { name: 'Close tool launcher', exact: true }),
  ).toBeVisible();
  const toolSearch = page.getByRole('textbox').last();
  await expect(toolSearch).toBeVisible();
  await toolSearch.click();
  await toolSearch.pressSequentially('Math');
  const mathToolItem = page
    .getByRole('button', { name: /^Math & Formula/ })
    .last();
  await expect(mathToolItem).toBeVisible();
  await mathToolItem.click();
  const canvasWorkspace = page.getByRole('button', {
    name: 'Canvas workspace',
  });
  await canvasWorkspace.dispatchEvent('click');
  const formulaEditor = page.getByRole('textbox').last();
  await expect(formulaEditor).toBeVisible();
  await page.getByText('Title', { exact: true }).click({ timeout: 15_000 });
  const noteEditor = page.getByRole('textbox', {
    name: 'Optional title or step note...',
  });
  await expect(noteEditor).toBeVisible();
  // Flutter web's semantics text input updates on keyboard events; `fill`
  // changes the proxy DOM value without reliably updating this TextField.
  await noteEditor.click();
  await expect(noteEditor).toBeFocused();
  await page.keyboard.insertText(canvasNodeText);
  await expect(noteEditor).toHaveValue(canvasNodeText);
  // Same keyboard-event caveat as the note editor: fill() does not update
  // the Flutter semantics TextField value for the formula field either.
  // The field seeds the quadratic placeholder template as its value, so
  // select-all + type replaces it.
  await formulaEditor.click();
  await formulaEditor.pressSequentially(formula);
  await formulaEditor.press('Control+A');
  await formulaEditor.pressSequentially(formula);
  await expect(formulaEditor).toHaveValue(formula);
  await page.getByRole('button', { name: 'Done', exact: true }).click();
  await expect(page.getByText(canvasNodeText, { exact: true })).toBeVisible();
  await expect(
    page.getByText(/Canvas sync status (?:CLOUD SYNCED|LOCAL SAVED)/),
  ).toBeVisible();

  const documentSwitcher = page.getByRole('button', {
    name: 'Switch document',
    exact: true,
  });
  await expect(documentSwitcher).toBeVisible();
  await documentSwitcher.click();
  // This app navigation path flushes the active project before switching, so
  // the persistence assertion covers the user-visible save lifecycle.
  await page.getByRole('button', { name: 'New blank Canvas', exact: true }).click();
  await expect.poll(() => page.url()).not.toBe(originalProjectUrl);
  await expect(page.getByRole('button', { name: 'Canvas workspace' })).toBeVisible();

  await page.goto('/library');
  await enableFlutterAccessibility(page);
  await expect(page.getByText('All Spaces', { exact: true }).last()).toBeVisible();
  await expect(createdProject).toBeVisible();
  await page.reload();
  await enableFlutterAccessibility(page);
  await expect(page.getByText('All Spaces', { exact: true }).last()).toBeVisible();
  await expect(createdProject).toBeVisible();
  await createdProject.click();
  await expect(page.getByRole('button', { name: 'Canvas workspace' })).toBeVisible();
  await expect(page.getByText(canvasNodeText, { exact: true })).toBeVisible();

  await page.goto('/library');
  await enableFlutterAccessibility(page);
  let failedCatalogRequests = 0;
  await page.route('**/rest/v1/**', async (route) => {
    failedCatalogRequests += 1;
    await route.fulfill({
      status: 503,
      contentType: 'application/json',
      body: JSON.stringify({ message: 'Injected local E2E service outage' }),
    });
  });
  await page.getByRole('switch', { name: 'Refresh projects' }).click();
  await expect(page.getByText('All Spaces', { exact: true }).last()).toBeVisible();
  await expect(createdProject).toBeVisible();
  expect(failedCatalogRequests).toBeGreaterThan(0);

  await page.unroute('**/rest/v1/**');
  await page.getByRole('switch', { name: 'Refresh projects' }).click();
  await expect(page.getByText('All Spaces', { exact: true }).last()).toBeVisible();
  await expect(createdProject).toBeVisible();
});

test('expired session returns to guest controls before another account signs in', async ({
  page, request,
}) => {
  const api = process.env.SUPABASE_URL;
  expect(api).toBe('http://127.0.0.1:54331');
  const apikey = process.env.SUPABASE_PUBLISHABLE_KEY;
  const unique = Date.now();
  const signOut = page.getByRole('switch', { name: 'Sign out', exact: true });
  const guest = page.getByRole('switch', { name: /Sign in to collaborate/i });
  await page.setViewportSize({ width: 1440, height: 900 });
  for (const account of [1, 2]) {
    const email = `varian-r1-${unique}-${account}@example.test`;
    const password = `QaR1-${unique}-${account}!`;
    const signup = await request.post(`${api}/auth/v1/signup`, {
      headers: { apikey }, data: { email, password },
    });
    expect(signup.ok()).toBe(true);
    let link;
    await expect.poll(async () => {
      link = await confirmationLinkFor(request, email);
      return Boolean(link);
    }).toBe(true);
    const verified = await request.get(link, { maxRedirects: 0 });
    expect([302, 303]).toContain(verified.status());
    await page.goto('/auth');
    await enableFlutterAccessibility(page);
    for (const [name, value] of [['Email', email], ['Password', password]]) {
      const field = page.getByRole('textbox', { name, exact: true });
      await field.click();
      await field.fill(value);
    }
    await page.getByRole('button', { name: 'SIGN IN', exact: true }).click();
    await expect.poll(() => page.evaluate((expected) =>
      Object.keys(localStorage).some(key =>
        /^sb-.*-auth-token$/i.test(key) &&
        JSON.parse(localStorage.getItem(key))?.user?.email === expected,
      ), email)).toBe(true);
    await page.goto('/library');
    await enableFlutterAccessibility(page);
    const skip = page.getByRole('button', { name: 'SKIP FOR NOW', exact: true });
    await expect(skip.or(signOut).first()).toBeVisible();
    if (await skip.isVisible()) await skip.click();
    await expect(signOut).toBeVisible();
    if (account === 1) {
      // Advance only this browser. Simulate GoTrue rejecting the expired refresh
      // token without touching server time, global auth policy or other clients.
      let rejected = false;
      const refresh = '**/auth/v1/token?grant_type=refresh_token*';
      await page.route(refresh, async route => {
        if (route.request().method() !== 'POST') return route.fallback();
        rejected = true;
        await route.fulfill({
          status: 400, json: { error_code: 'refresh_token_not_found', msg: 'Refresh Token Not Found' },
        });
      });
      await page.clock.setFixedTime(new Date(Date.now() + 2 * 3600_000));
      await page.reload();
      await enableFlutterAccessibility(page);
      await expect.poll(() => rejected).toBe(true);
      await expect(guest).toBeVisible();
      await page.unroute(refresh);
      await page.clock.setFixedTime(new Date());
    } else {
      await signOut.click();
      await expect(guest).toBeVisible();
    }
    await expect(signOut).toHaveCount(0);
    await expect.poll(() => page.evaluate(() =>
      Object.keys(localStorage).some(key => /^sb-.*-auth-token$/i.test(key)),
    )).toBe(false);
  }
});
