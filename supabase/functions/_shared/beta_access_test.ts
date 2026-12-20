import { canUseBeta } from "./beta_access.ts";

Deno.test("beta requires the trusted boolean claim of a non-guest", () => {
  const spoof = { user_metadata: { varian_beta: true }, app_metadata: {} };
  for (
    const user of [
      {},
      spoof,
      { app_metadata: { varian_beta: "true" } },
      { is_anonymous: true, app_metadata: { varian_beta: true } },
    ]
  ) {
    if (canUseBeta(user)) throw new Error("unexpected beta grant");
  }
  if (!canUseBeta({ app_metadata: { varian_beta: true } })) {
    throw new Error("beta participant rejected");
  }
});
