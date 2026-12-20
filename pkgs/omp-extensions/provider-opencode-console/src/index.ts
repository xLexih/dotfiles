import type {ExtensionFactory} from "@oh-my-pi/pi-coding-agent";
import {login} from "../../shared/index";
import {catalogFetch} from "./catalog.ts";

const name = "OpenCode Console (pay-as-you-go)";

const consoleProvider: ExtensionFactory = pi => {
  pi.registerProvider("opencode-console", {
    baseUrl: "https://opencode.ai/inference/openai/v1",
    api: "openai-completions",
    authHeader: true,
    oauth: {
      name,
      login: login(name, "oc_sk_...", async (key, fetchImpl, signal) => {
        const {models, denied} = await catalogFetch(key, fetchImpl, signal);
        if (denied) throw new Error(denied);
        if (!models.length) throw new Error("No eligible paid OpenCode Console chat models for this key");
      }),
    },
    async fetchDynamicModels(apiKey) {
      const key = apiKey?.trim();
      if (!key) return [];
      const {models, denied} = await catalogFetch(key);
      // OMP retains the previous catalog if discovery throws, even on a revoked key.
      if (denied) pi.logger.warn(denied);
      return models;
    },
  });
};

export default consoleProvider;
