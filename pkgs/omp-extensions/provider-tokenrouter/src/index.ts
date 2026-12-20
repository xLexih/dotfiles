import type {ExtensionFactory} from "@oh-my-pi/pi-coding-agent";
import {login} from "../../shared/index";
import {BASE_URL, modelBuild, routesFetch} from "./catalog.ts";

const tokenrouterProvider: ExtensionFactory = pi => {
	const keyName = "TOKENROUTER_API_KEY";
	pi.registerProvider("tokenrouter", {
		baseUrl: BASE_URL,
		api: "openai-completions",
		...(process.env[keyName]?.trim() ? {apiKey: keyName} : {}),
		oauth: {
			name: "TokenRouter",
			login: login("TokenRouter", "sk-...", async (key, fetchImpl, signal) => {
				const routes = await routesFetch(key, fetchImpl, signal);
				if (!routes.length) throw new Error("No supported TokenRouter chat models listed for this key");
			}),
		},
		async fetchDynamicModels(key) {
			const routes = await routesFetch(key);
			if (!routes.length) return [];
			// Only the running OMP host provides this virtual module, not standalone Bun.
			const {getBundledModelReferenceIndex, resolveModelReference} = await import("@oh-my-pi/pi-catalog/identity");
			const index = getBundledModelReferenceIndex();
			return routes.map(route => modelBuild(route, resolveModelReference(route.id, index)));
		},
	});
};

export default tokenrouterProvider;
