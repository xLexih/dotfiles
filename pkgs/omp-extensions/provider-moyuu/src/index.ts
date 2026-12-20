import type {ExtensionAPI} from "@oh-my-pi/pi-coding-agent";
import {login} from "../../shared/index";
import {baseUrl, tokenBlock, usageFetch} from "./api.ts";
import {catalogFetch} from "./catalog.ts";
import {type CatalogSummary, reportFetch} from "./usage.ts";

const signIn = login("Moyuu", "sk-...", async (key, fetchImpl, signal) => {
  const blocked = tokenBlock(await usageFetch(key, fetchImpl, signal));
  if (blocked) throw new Error(blocked);
});

export default function moyuuProvider(pi: ExtensionAPI, fetchImpl: typeof fetch = fetch, env = process.env) {
  const environmentKey = env.MOYUU_API_KEY?.trim();
  const forcedGroup = env.MOYUU_GROUP?.trim() || undefined;
  let loginAttempt = 0;
  let active: {key?: string; summary?: CatalogSummary} = {key: environmentKey};

  pi.registerProvider("moyuu", {
    baseUrl,
    api: "openai-completions",
    ...(environmentKey ? {apiKey: environmentKey} : {}),
    authHeader: true,
    oauth: {
      name: "Moyuu",
      async login(callbacks) {
        const attempt = ++loginAttempt;
        const key = await signIn(callbacks);
        if (attempt !== loginAttempt) throw new Error("Moyuu login superseded");
        active = {key};
        return key;
      },
    },
    async fetchDynamicModels(apiKey) {
      const key = apiKey?.trim();
      const snapshot = {key};
      active = snapshot;
      if (!key) return [];
      try {
        const {models, group, limits} = await catalogFetch(key, forcedGroup, fetchImpl);
        if (active !== snapshot) return [];
        active.summary = {group, modelCount: models.length, limits};
        return models;
      } catch (error) {
        // Throwing lets OMP keep the previous key's cached catalog.
        if (active === snapshot) pi.logger.warn("Moyuu discovery failed", {error: String(error)});
        return [];
      }
    },
    usage: {
      id: "moyuu",
      usesRequestKey: true,
      retainLastGoodOnFailure: false,
      async fetchUsage({credential, signal}, ctx) {
        const key = credential.type === "api_key" && credential.apiKey?.trim();
        if (!key) return null;
        const summary = active.key === key ? active.summary : undefined;
        const {report} = await reportFetch(key, summary, ctx.fetch as typeof fetch, signal);
        return report;
      },
    },
  });

  pi.registerCommand("moyuu-usage", {
    description: "Show Moyuu token quota, expiry and model limits",
    async handler(_args, ctx) {
      let snapshot = active;
      try {
        const resolved = await ctx.modelRegistry.getApiKeyForProvider("moyuu", ctx.sessionManager.getSessionId());
        if (active !== snapshot) return;
        const key = resolved?.trim();
        if (snapshot.key !== key) {
          snapshot = {key};
          active = snapshot;
        }
        if (!key) {
          ctx.ui.notify("Moyuu: run /login moyuu or set MOYUU_API_KEY.", "info");
          return;
        }
        const {text} = await reportFetch(key, snapshot.summary, fetchImpl);
        if (active === snapshot) ctx.ui.notify(text, "info");
      } catch (error) {
        if (active !== snapshot) return;
        ctx.ui.notify(`Moyuu usage failed: ${error instanceof Error ? error.message : String(error)}`, "error");
      }
    },
  });
}
