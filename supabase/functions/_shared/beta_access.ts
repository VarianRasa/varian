// Only pass the user returned by auth.getUser, never the request body.
export function canUseBeta(user: {
  is_anonymous?: boolean;
  app_metadata?: Record<string, unknown>;
}): boolean {
  return user.is_anonymous !== true && user.app_metadata?.varian_beta === true;
}
