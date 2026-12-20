import type {ExtensionAPI} from "@oh-my-pi/pi-coding-agent";
import {baseUrl, oauth, provider, usage} from "./account";
import {modelsFetch} from "./models";

export default function clineProvider(pi: ExtensionAPI) {
  const enabled = process.env.CLINE_ENABLE_PAID === "1";
  if (enabled) {
    pi.registerProvider(provider, {
      baseUrl,
      api: "openai-completions",
      apiKey: process.env.CLINE_API_KEY?.trim() ? "CLINE_API_KEY" : undefined,
      oauth,
      usage,
      fetchDynamicModels: async key => key?.trim() ? modelsFetch() : [],
    });
  }

  pi.registerCommand("cline-api", {
    description: "Inspect or refresh Cline's paid API models",
    async handler(args, {modelRegistry, ui}) {
      if (!enabled) {
        ui.notify("Cline API disabled. Free models are not available via API. To spend credits, set CLINE_ENABLE_PAID=1 and restart OMP.", "info");
        return;
      }
      const command = args.trim() || "status";
      if (!["status", "models", "update", "test"].includes(command)) {
        ui.notify("Usage: /cline-api [status|models|update|test]", "info");
        return;
      }
      if (!modelRegistry.hasConcreteAuth(provider)) {
        ui.notify("Use /login cline-api or set CLINE_API_KEY to access Cline's paid API.", "warning");
        return;
      }
      if (command === "update") {
        await modelRegistry.refreshDiscoverableProviders([provider], "online");
      }
      const state = modelRegistry.getProviderDiscoveryState(provider);
      const models = modelRegistry.getProviderModels(provider);
      const stale = state?.error !== undefined || state?.stale;
      if (command === "models") {
        const list = models.map(model => `${provider}/${model.id}`).join("\n");
        ui.notify(list || "No Cline models registered.", "info");
      } else if (command === "test" && models.length && !stale) {
        ui.notify(`Billable request: omp -p --model ${provider}/${models[0]!.id} "Reply with exactly OK"`, "warning");
      } else if (stale) {
        ui.notify(`Cline catalog refresh failed. ${models.length} cached model(s). ${state?.error ?? ""}`.trim(), "warning");
      } else {
        ui.notify(`Cline API (paid): ${models.length} model(s). Use /cline-api models or /cline-api update.`, "info");
      }
    },
  });
}
