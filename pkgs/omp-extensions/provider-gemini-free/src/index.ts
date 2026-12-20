import type {ExtensionFactory} from "@oh-my-pi/pi-coding-agent";
import {login} from "../../shared/index";
import {BASE_URL, modelsFetch} from "./catalog.ts";

const geminiFreeProvider: ExtensionFactory = pi => {
	const keyName = "GEMINI_FREE_API_KEY";
	pi.registerProvider("gemini-free", {
		baseUrl: BASE_URL,
		api: "google-generative-ai",
		...(process.env[keyName]?.trim() ? {apiKey: keyName} : {}),
		oauth: {
			name: "Google AI Studio (Free Tier project)",
			login: login("Gemini Free Tier project", "Google AI Studio API key", async (key, fetchImpl, signal) => {
				const models = await modelsFetch(key, fetchImpl, signal);
				if (!models.length) throw new Error("No supported Gemini Free Tier models listed for this key");
			}),
		},
		fetchDynamicModels: modelsFetch,
	});
};

export default geminiFreeProvider;
