// Routes small typed decisions to a local or work classifier model.
//
// Configuration comes from the environment (set per machine in ~/.zshrc.local):
//
//   DECISION_LOCAL_URL        local classifier endpoint (default http://localhost:8741/v1)
//   DECISION_LOCAL_MODEL      local classifier model id (default h2o-lightning-4b)
//   DECISION_WORK_URL         work classifier endpoint; unset disables the work backend
//   DECISION_WORK_MODEL       work classifier model id (default gpt-6-luna)
//   DECISION_WORK_API_KEY_CMD command whose stdout is the work API key
//   DECISION_WORK_HOSTS       comma-separated git remote hosts that count as work repos
//   PERSONAL=1                always use the local backend
import { execFileSync } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";
import type { ClassifierAnswer, ClassifierQuestion, JsonObject } from "@earendil-works/pi-ai";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

type BackendName = "local" | "work";

const LOCAL_PROVIDER = "h2o-local";
const WORK_PROVIDER = "pfb-decisions";
const ZERO_COST = { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 };

const localModelId = () => process.env.DECISION_LOCAL_MODEL ?? "h2o-lightning-4b";
const workModelId = () => process.env.DECISION_WORK_MODEL ?? "gpt-6-luna";

// The lazy classifier wrappers live inside pi-ai but are not re-exported from
// the entry point extensions resolve, so load them from the installed package.
async function loadLazyApi(name: "openai-decisions" | "typesafe-system-one") {
	const candidates = [
		`@earendil-works/pi-ai/api/${name}.lazy.js`,
		join(homedir(), ".pi/agent/npm/node_modules/@earendil-works/pi-ai/dist/api", `${name}.lazy.js`),
	];
	let lastError: unknown;
	for (const candidate of candidates) {
		try {
			return await import(candidate);
		} catch (error) {
			lastError = error;
		}
	}
	throw lastError;
}

function gitRemoteHosts(cwd: string): string[] {
	let output = "";
	try {
		output = execFileSync("git", ["-C", cwd, "config", "--get-regexp", "^remote\\..*\\.url$"], {
			encoding: "utf8",
			stdio: ["ignore", "pipe", "ignore"],
			timeout: 1000,
		});
	} catch {
		return [];
	}
	return output
		.split("\n")
		.map((line) => line.slice(line.indexOf(" ") + 1).trim())
		.filter(Boolean)
		.map((url) => {
			if (url.startsWith("git@")) {
				const separator = url.indexOf(":");
				return separator === -1 ? undefined : url.slice(4, separator).toLowerCase();
			}
			try {
				return new URL(url).hostname.toLowerCase();
			} catch {
				return undefined;
			}
		})
		.filter((host): host is string => host !== undefined);
}

function selectBackend(cwd: string): BackendName {
	if (process.env.PERSONAL === "1") return "local";
	const hosts = (process.env.DECISION_WORK_HOSTS ?? "")
		.split(",")
		.map((host) => host.trim().toLowerCase())
		.filter(Boolean);
	if (hosts.length > 0 && gitRemoteHosts(cwd).some((host) => hosts.includes(host))) return "work";
	return "local";
}

function workApiKey(): string {
	const command = process.env.DECISION_WORK_API_KEY_CMD;
	if (!command) return "local";
	return execFileSync("/bin/sh", ["-c", command], {
		encoding: "utf8",
		stdio: ["ignore", "pipe", "pipe"],
		timeout: 10_000,
	}).trim();
}

function answerText(answer: ClassifierAnswer): string {
	switch (answer.type) {
		case "choice": return answer.choice;
		case "score": return String(answer.score);
		case "bool": return String(answer.probability);
	}
}

function classifierModel(id: string, api: "typesafe-system-one" | "openai-decisions") {
	return {
		type: "classifier" as const,
		id,
		name: `${id} decision`,
		api,
		input: ["text"] as ("text" | "image")[],
		cost: ZERO_COST,
		contextWindow: 128_000,
	};
}

export default async function decisionRouter(pi: ExtensionAPI): Promise<void> {
	const typesafe = await loadLazyApi("typesafe-system-one");
	pi.registerProvider(LOCAL_PROVIDER, {
		name: "Local decision",
		baseUrl: process.env.DECISION_LOCAL_URL ?? "http://localhost:8741/v1",
		apiKey: "local",
		authHeader: true,
		api: "typesafe-system-one",
		classifiers: { "typesafe-system-one": typesafe.typesafeSystemOneApi() },
		models: [classifierModel(localModelId(), "typesafe-system-one")],
	});

	const workUrl = process.env.DECISION_WORK_URL;
	if (workUrl) {
		const decisions = await loadLazyApi("openai-decisions");
		pi.registerProvider(WORK_PROVIDER, {
			name: "Work decision",
			baseUrl: workUrl,
			apiKey: process.env.DECISION_WORK_API_KEY_CMD ?? "local",
			authHeader: true,
			api: "openai-decisions",
			classifiers: { "openai-decisions": decisions.openAIDecisionsApi() },
			models: [classifierModel(workModelId(), "openai-decisions")],
		});
	}

	pi.registerTool({
		name: "decide",
		label: "Decision",
		description:
			"Answer a small typed decision question with the local or work decision model. This does not change the chat model.",
		promptSnippet:
			"Use decide(state, questions) for a small classification or choice. The backend follows the Git remote unless overridden.",
		promptGuidelines: [
			"Use decide for small typed choices, yes/no decisions, or scores; do not use it as a chat or generation model.",
		],
		parameters: Type.Object({
			state: Type.Record(
				Type.String(),
				Type.Union([
					Type.String(),
					Type.Number(),
					Type.Boolean(),
					Type.Null(),
					Type.Array(Type.Any()),
					Type.Record(Type.String(), Type.Any()),
				]),
			),
			questions: Type.Record(
				Type.String(),
				Type.Union([
					Type.Object({
						type: Type.Literal("choice"),
						instructions: Type.String(),
						criteria: Type.Record(Type.String(), Type.String()),
					}),
					Type.Object({
						type: Type.Literal("bool"),
						instructions: Type.String(),
						criteria: Type.Object({ true: Type.String(), false: Type.String() }),
					}),
					Type.Object({
						type: Type.Literal("score"),
						instructions: Type.String(),
						criteria: Type.Array(Type.String()),
					}),
				]),
			),
			backend: Type.Optional(Type.Union([Type.Literal("local"), Type.Literal("work"), Type.Literal("auto")])),
		}),
		async execute(_toolCallId, params, signal, _onUpdate, ctx: ExtensionContext) {
			const requested: BackendName =
				params.backend && params.backend !== "auto" ? params.backend : selectBackend(ctx.cwd);
			const useWork = requested === "work" && Boolean(process.env.DECISION_WORK_URL);
			const provider = useWork ? WORK_PROVIDER : LOCAL_PROVIDER;
			const modelId = useWork ? workModelId() : localModelId();
			const details = { backend: useWork ? "work" : "local", provider, model: modelId };

			const model = ctx.modelRegistry.findOfType("classifier", provider, modelId);
			if (!model) {
				return {
					content: [{ type: "text", text: `Decision failed: ${provider}/${modelId} is not registered` }],
					details,
					isError: true,
				};
			}

			let apiKey = "local";
			if (useWork) {
				try {
					apiKey = workApiKey();
				} catch (error) {
					return {
						content: [
							{ type: "text", text: `Decision failed: could not resolve the work API key: ${String(error)}` },
						],
						details,
						isError: true,
					};
				}
			}

			const result = await ctx.modelRegistry.classify(
				model,
				{ state: params.state as JsonObject, questions: params.questions as Record<string, ClassifierQuestion> },
				{
					apiKey,
					signal: signal ? AbortSignal.any([signal, AbortSignal.timeout(30_000)]) : AbortSignal.timeout(30_000),
					maxRetries: 0,
				},
			);
			if (result.stopReason !== "stop") {
				return {
					content: [{ type: "text", text: `Decision failed: ${result.errorMessage ?? result.stopReason}` }],
					details,
					isError: true,
				};
			}

			const [answer] = Object.values(result.answers);
			return {
				content: [
					{
						type: "text",
						text: answer
							? `${details.backend} (${provider}/${modelId}): ${answerText(answer)}`
							: "Decision failed: no answer returned",
					},
				],
				details,
				isError: answer === undefined,
			};
		},
	});
}