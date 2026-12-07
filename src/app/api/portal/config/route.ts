import { planDefaults, proofMode, proofRequiredFor, validatedGamepassUrl, gamepassConfig, env } from "@/server/config";
import { route } from "@/server/http";

export const dynamic = "force-dynamic";

/** Public, non-secret portal configuration. */
export const GET = route(async () => {
  const free = planDefaults("free");
  const premium = planDefaults("premium");
  const premiumReady = Boolean(gamepassConfig() && env("ROBLOX_OPEN_CLOUD_API_KEY") && validatedGamepassUrl());
  return {
    proof_mode: proofMode(),
    proof_required: { free: proofRequiredFor("free"), premium: proofRequiredFor("premium") },
    premium_available: premiumReady,
    gamepass_url: premiumReady ? validatedGamepassUrl() : null,
    plans: {
      free: { daily_play_limit: free.dailyPlayLimit, history_limit: free.historyLimit, favorites_limit: free.favoritesLimit },
      premium: { daily_play_limit: premium.dailyPlayLimit, history_limit: premium.historyLimit, favorites_limit: premium.favoritesLimit },
    },
  };
});
