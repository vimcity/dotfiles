import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const SPLASH_URL = process.env.SPLASH_BASE_URL ?? "http://127.0.0.1:8001";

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

async function generateTitle(text: string, model: string, baseUrl = SPLASH_URL): Promise<string> {
    const body = JSON.stringify({
        model,
        messages: [
            {
                role: "system",
                content: "This is the first prompt of a conversation with an AI agent, in 3-6 words give a title for this session based on it. Return ONLY the title, nothing else. Use lower case, no quotes, no dashes. Be pithy, cool, specific, concise.",
            },
            { role: "user", content: "This is the prompt: " + text.slice(0, 600) },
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

export default function titleRenamer(pi: ExtensionAPI): void {
    pi.on("input", async (event, ctx) => {
        if (event.source !== "interactive") return;

        const userMessages = ctx.sessionManager.getEntries().filter(
            (entry) => entry.type === "message" && (entry as any).message?.role === "user",
        );
        if (userMessages.length > 1) return;

        const text = event.text.trim();
        if (!text) return;

        void (async () => {
            try {
                if (await isSplashReady()) {
                    const model = await getTitleModel();
                    pi.setSessionName(await generateTitle(text, model));
                } else {
                    const model = ctx.model;
                    const baseUrl = model ? ctx.modelRegistry.getProvider(model.provider)?.baseUrl : undefined;
                    if (!model || !baseUrl) throw new Error("Current model provider has no API base URL");
                    pi.setSessionName(await generateTitle(text, model.id, baseUrl));
                }
            } catch (error) {
                console.error("Session title generation failed:", error);
            }
        })();

        return { action: "continue" };
    });
}
