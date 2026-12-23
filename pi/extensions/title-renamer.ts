import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const SPLASH_URL = process.env.SPLASH_BASE_URL ?? "http://127.0.0.1:8001";

/**
 * Rename stages, keyed by user-message count (including the current one).
 * The highest stage whose threshold is met fires, and each stage fires once;
 * later stages refine the title as the session develops.
 */
const TITLE_STAGES = [
    {
        at: 10,
        instruction:
            "This is a conversation with an AI agent. In 2-3 words give a title for this session. Return ONLY the title, nothing else. Use lower case, no quotes, no dashes. Be pithy, cool, specific, concise.",
    },
    {
        at: 20,
        instruction:
            "This is an ongoing conversation with an AI agent. Give a title of up to 4-6 words that reflects what the session actually became, not just the opening request. Return ONLY the title, nothing else. Use lower case, no quotes, no dashes.",
    },
];

const STAGE_ENTRY_TYPE = "title-renamer";

interface SplashChatResponse {
    choices: Array<{ message: { content: string } }>;
}

async function getTitleModel(): Promise<string> {
    const resp = await fetch(`${SPLASH_URL}/v1/models`, {
        headers: process.env.SPLASH_API_KEY ? { Authorization: `Bearer ${process.env.SPLASH_API_KEY}` } : {},
        signal: AbortSignal.timeout(2000),
    });
    if (!resp.ok)
        throw new Error(`Splash model lookup failed: HTTP ${resp.status}`);
    const data = (await resp.json()) as { data?: Array<{ id: string }> };
    const model = data.data?.[0]?.id;
    if (!model)
        throw new Error("Splash returned no available models");
    return model;
}

async function generateTitle(instruction: string, text: string, model: string, baseUrl = SPLASH_URL): Promise<string> {
    const body = JSON.stringify({
        model,
        messages: [
            { role: "system", content: instruction },
            { role: "user", content: "This is the conversation so far: " + text },
        ],
        max_tokens: 128,
        temperature: 0.2,
        reasoning_effort: "none",
        chat_template_kwargs: { enable_thinking: false },
    });

    const resp = await fetch(`${baseUrl}/v1/chat/completions`, {
        method: "POST",
        headers: {
            "Content-Type": "application/json",
            ...(process.env.SPLASH_API_KEY ? { Authorization: `Bearer ${process.env.SPLASH_API_KEY}` } : {}),
        },
        body,
        signal: AbortSignal.timeout(10000),
    });

    if (!resp.ok) throw new Error(`Splash title request failed: HTTP ${resp.status}`);

    const data = (await resp.json()) as SplashChatResponse;
    const title = data.choices?.[0]?.message?.content?.trim() ?? "";
    const cleanedTitle = title
        .split("\n")[0]
        .replace(/^(title:\s*|["'`])|["'`]$/gi, "")
        .replace(/\s+/g, " ")
        .trim()
        .slice(0, 80);
    if (!cleanedTitle) throw new Error("Splash returned an empty title");
    return cleanedTitle;
}

async function isSplashReady(): Promise<boolean> {
    try {
        const resp = await fetch(`${SPLASH_URL}/ready`, {
            headers: process.env.SPLASH_API_KEY ? { Authorization: `Bearer ${process.env.SPLASH_API_KEY}` } : {},
            signal: AbortSignal.timeout(2000),
        });
        return resp.ok;
    } catch {
        return false;
    }
}

function entryText(entry: unknown): string {
    const message = (entry as { message?: { role?: string; content?: unknown } })?.message;
    if (!message) return "";
    const content = message.content;
    if (typeof content === "string") return content;
    if (Array.isArray(content)) {
        return content
            .filter((part): part is { type: "text"; text: string } => (part as { type?: string })?.type === "text")
            .map((part) => part.text)
            .join("\n");
    }
    return "";
}

/** Highest title stage already applied, recovered from session entries (-1 = none). */
function lastAppliedStage(entries: unknown[]): number {
    let stage = -1;
    for (const entry of entries) {
        if ((entry as { type?: string; customType?: string }).type !== "custom") continue;
        if ((entry as { customType?: string }).customType !== STAGE_ENTRY_TYPE) continue;
        const data = (entry as { data?: { stage?: number } }).data;
        if (typeof data?.stage === "number" && data.stage > stage) stage = data.stage;
    }
    return stage;
}

export default function titleRenamer(pi: ExtensionAPI): void {
    pi.on("input", async (event, ctx) => {
        if (event.source !== "interactive") return;

        const text = event.text.trim();
        if (!text) return;

        const entries = ctx.sessionManager.getEntries() as unknown[];
        // The input event fires before the current message is stored, so count
        // stored user messages plus the one being submitted.
        const priorUserTexts = entries
            .filter((entry) => (entry as { type?: string }).type === "message")
            .filter((entry) => (entry as { message?: { role?: string } }).message?.role === "user")
            .map(entryText)
            .filter((t) => t.trim().length > 0);

        const count = priorUserTexts.length + 1;
        let stageIndex = -1;
        for (let i = 0; i < TITLE_STAGES.length; i++) {
            if (count >= TITLE_STAGES[i].at) stageIndex = i;
        }
        if (stageIndex < 0 || stageIndex <= lastAppliedStage(entries)) return { action: "continue" };

        // Never overwrite a name the user set manually; only refine titles this
        // extension generated (detected by the presence of a stage entry).
        if (pi.getSessionName() && lastAppliedStage(entries) < 0) return { action: "continue" };

        // Early stages name the opening request; later stages also see where it went.
        const first = priorUserTexts[0]?.slice(0, 600) ?? text.slice(0, 600);
        const context = first === text ? first : `${first}\n\n...later...\n\n${text.slice(0, 600)}`;

        void (async () => {
            try {
                let title: string;
                if (await isSplashReady()) {
                    const model = await getTitleModel();
                    title = await generateTitle(TITLE_STAGES[stageIndex].instruction, context, model);
                } else {
                    const model = ctx.model;
                    const baseUrl = model ? ctx.modelRegistry.getProvider(model.provider)?.baseUrl : undefined;
                    if (!model || !baseUrl) throw new Error("Current model provider has no API base URL");
                    title = await generateTitle(TITLE_STAGES[stageIndex].instruction, context, model.id, baseUrl);
                }
                pi.setSessionName(title);
                pi.appendEntry(STAGE_ENTRY_TYPE, { stage: stageIndex });
            } catch (error) {
                console.error("Session title generation failed:", error);
            }
        })();

        return { action: "continue" };
    });
}
