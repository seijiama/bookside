import { mkdir } from "node:fs/promises";
import {
	bookServer,
	bookToolActivity,
	bookToolNames,
	emitBookReading,
	isBookTool,
} from "./book-tools.js";
import { maxCodexEventBytes, saveGeneratedImage } from "./generated-image.js";
import {
	jsonLines,
	runtimeEnvironment,
	startChild,
	stopChild,
} from "./process.js";
import type { AccountStatus, Emit, Request } from "./types.js";
import { codexUsage } from "./usage.js";

export function codexArguments(request?: Request): string[] {
	const server = request ? bookServer(request) : undefined;
	return [
		"app-server",
		"--stdio",
		"--strict-config",
		"--disable",
		"shell_tool",
		"--disable",
		"plugins",
		"--disable",
		"apps",
		"--disable",
		"multi_agent",
		"--enable",
		"image_generation",
		"--disable",
		"view_image",
		"--disable",
		"skill_search",
		"--disable",
		"tool_suggest",
		"--disable",
		"sleep_tool",
		"-c",
		'web_search="disabled"',
		"-c",
		"project_doc_max_bytes=0",
		"-c",
		"skills.include_instructions=false",
		"-c",
		"skills.bundled.enabled=false",
		"-c",
		"tools.update_plan.enabled=false",
		...(server
			? [
					"-c",
					`mcp_servers.bookside.command=${JSON.stringify(server.command)}`,
					"-c",
					`mcp_servers.bookside.args=${JSON.stringify(server.args)}`,
					"-c",
					`mcp_servers.bookside.env.BOOKSIDE_DATA_DIR=${JSON.stringify(server.env.BOOKSIDE_DATA_DIR)}`,
					"-c",
					`mcp_servers.bookside.enabled_tools=${JSON.stringify(bookToolNames)}`,
					"-c",
					'mcp_servers.bookside.default_tools_approval_mode="auto"',
					"-c",
					"mcp_servers.bookside.required=true",
					"-c",
					"mcp_servers.bookside.startup_timeout_sec=30",
					"-c",
					"mcp_servers.bookside.tool_timeout_sec=120",
				]
			: []),
	];
}

class CodexConnection {
	private child;
	private serial = 0;
	private pending = new Map<
		number,
		{
			resolve: (value: any) => void;
			reject: (error: Error) => void;
			timer: ReturnType<typeof setTimeout>;
		}
	>();
	onEvent: (method: string, params: any) => void = () => {};
	onFailure: (error: Error) => void = () => {};
	constructor(
		private request: Request,
		private signal: AbortSignal,
	) {
		if (!request.codexPath) throw new Error("Install the Codex CLI first.");
		this.child = startChild(
			request.codexPath,
			codexArguments(request),
			request.workspace,
			{ ...runtimeEnvironment(), CODEX_HOME: request.codexHome },
		);
		jsonLines(
			this.child,
			(record) => {
				if (record.method && record.id !== undefined) {
					this.send({
						id: record.id,
						error: {
							code: -32601,
							message: "This reading client does not provide this capability.",
						},
					});
				} else if (record.id !== undefined) {
					const request = this.pending.get(record.id);
					if (!request) return;
					clearTimeout(request.timer);
					this.pending.delete(record.id);
					record.error
						? request.reject(
								new Error(record.error.message || "Codex connection error"),
							)
						: request.resolve(record.result);
				} else if (record.method)
					this.onEvent(record.method, record.params ?? {});
			},
			(error) => this.fail(error),
			maxCodexEventBytes,
		);
		this.child.stderr.on("data", () => {});
		this.child.on("error", (error) => this.fail(error));
		this.child.on("close", () =>
			this.fail(new Error("The Codex connection was closed.")),
		);
		signal.addEventListener("abort", this.cancel, { once: true });
	}
	private cancel = () => {
		this.fail(new Error("The request was stopped."));
		this.close();
	};
	private fail(error: Error) {
		for (const pending of this.pending.values()) {
			clearTimeout(pending.timer);
			pending.reject(error);
		}
		this.pending.clear();
		this.onFailure(error);
	}
	private send(value: unknown) {
		if (this.child.stdin.writable)
			this.child.stdin.write(JSON.stringify(value) + "\n");
	}
	call(method: string, params: unknown, timeout = 20000): Promise<any> {
		if (this.signal.aborted)
			return Promise.reject(new Error("The request was stopped."));
		const id = ++this.serial;
		return new Promise((resolve, reject) => {
			const timer = setTimeout(() => {
				this.pending.delete(id);
				reject(new Error("The Codex connection timed out."));
			}, timeout);
			this.pending.set(id, { resolve, reject, timer });
			this.send({ id, method, params });
		});
	}
	async initialize() {
		await this.call("initialize", {
			clientInfo: {
				name: "bookside",
				title: "Bookside",
				version: this.request.clientVersion ?? "dev",
			},
		});
		this.send({ method: "initialized", params: {} });
	}
	async status(): Promise<AccountStatus> {
		const result = await this.call("account/read", { refreshToken: false });
		const account = result.account;
		return {
			connected: account?.type === "chatgpt",
			billing:
				account?.type === "chatgpt" ? "subscription" : account ? "api" : "none",
			label:
				account?.type === "chatgpt"
					? `ChatGPT ${account.planType || "subscription"} connected`
					: account
						? "Connected with an API key. Sign in with ChatGPT."
						: "ChatGPT sign-in required",
		};
	}
	close() {
		this.signal.removeEventListener("abort", this.cancel);
		this.onFailure = () => {};
		stopChild(this.child);
	}
}

async function connection(request: Request, signal: AbortSignal) {
	await mkdir(request.codexHome, { recursive: true, mode: 0o700 });
	const client = new CodexConnection(request, signal);
	try {
		await client.initialize();
		return client;
	} catch (error) {
		client.close();
		throw error;
	}
}

export async function codexStatus(
	request: Request,
	signal: AbortSignal,
	emit?: Emit,
): Promise<AccountStatus> {
	if (!request.codexPath)
		return { connected: false, billing: "none", label: "Codex CLI not installed" };
	const client = await connection(request, signal);
	try {
		const status = await client.status();
		if (status.connected && emit) {
			const result = await client.call("model/list", { includeHidden: false });
			emit({
				type: "models",
				models: (result.data ?? []).map((model: any) => ({
					id: model.model ?? model.id,
					label: model.displayName ?? model.model ?? model.id,
				})),
			});
		}
		return status;
	} finally {
		client.close();
	}
}

export async function codexLogin(
	request: Request,
	signal: AbortSignal,
	emit: Emit,
): Promise<AccountStatus> {
	const client = await connection(request, signal);
	let loginID: string | undefined;
	try {
		await new Promise<void>((resolve, reject) => {
			const timer = setTimeout(
				() => reject(new Error("The sign-in timed out.")),
				240000,
			);
			const finish = (error?: Error) => {
				clearTimeout(timer);
				error ? reject(error) : resolve();
			};
			client.onFailure = finish;
			client.onEvent = (method, params) => {
				if (method === "account/login/completed")
					finish(
						params.success
							? undefined
							: new Error("The ChatGPT sign-in was not completed."),
					);
			};
			client
				.call("account/login/start", { type: "chatgpt" })
				.then((result) => {
					loginID = result.loginId;
					emit({
						type: "login_url",
						url: result.authUrl,
						openAutomatically: true,
					});
				})
				.catch(finish);
		});
		return await client.status();
	} finally {
		if (signal.aborted && loginID)
			await client
				.call("account/login/cancel", { loginId: loginID }, 1000)
				.catch(() => {});
		client.close();
	}
}

export async function codexChat(
	request: Request,
	instructions: string,
	prompt: string,
	signal: AbortSignal,
	emit: Emit,
): Promise<string> {
	const client = await connection(request, signal);
	try {
		const status = await client.status();
		emit({ type: "status", status });
		if (!status.connected) throw new Error(status.label);
		const models = await client.call("model/list", { includeHidden: false });
		const selected = request.model
			? models.data?.find(
					(model: any) =>
						model.model === request.model || model.id === request.model,
				)
			: (models.data?.find((model: any) => model.isDefault) ??
				models.data?.[0]);
		if (!selected)
			throw new Error(
				"No Codex model is available for this account.",
			);
		const thread = await client.call("thread/start", {
			ephemeral: true,
			modelProvider: "openai",
			model: selected.model ?? selected.id,
			baseInstructions: instructions,
			developerInstructions:
				"Use supplied text and successful bookside tool results as evidence. Choose the explanation format yourself unless the user specifies one. Only explicitly configured bookside read-only tools and official image_gen.imagegen are permitted. Use book tools when more pages are needed. Do not read arbitrary files or reference local image paths. The app displays generated images automatically.",
			cwd: request.workspace,
			sandbox: "read-only",
			approvalPolicy: "never",
		});
		emit({
			type: "isolation",
			profile: "app-owned CODEX_HOME",
			tools:
				"official image generation enabled; shell, plugins, apps, multi-agent and web search disabled",
			model: selected.model ?? selected.id,
		});
		return await new Promise<string>((resolve, reject) => {
			let text = "",
				activeTurn: string | undefined;
			let settled = false,
				imageCount = 0;
			let pendingImages = Promise.resolve();
			const imageItems = new Set<string>();
			const timer = setTimeout(() => {
				client
					.call(
						"turn/interrupt",
						{ threadId: thread.thread.id, turnId: activeTurn },
						1000,
					)
					.catch(() => {});
				finish(new Error("The answer timed out. Try again."));
			}, 600000);
			const finish = (error?: Error) => {
				if (settled) return;
				if (error) {
					settled = true;
					clearTimeout(timer);
					reject(error);
					return;
				}
				// turn/completed can arrive before asynchronous image persistence finishes.
				void pendingImages.then(() => {
					if (settled) return;
					settled = true;
					clearTimeout(timer);
					if (text.trim() || imageCount) resolve(text);
					else reject(new Error("Codex returned an empty answer."));
				}, finish);
			};
			client.onFailure = finish;
			client.onEvent = (method, params) => {
				if (settled) return;
				if (params.threadId && params.threadId !== thread.thread.id) return;
				if (method === "thread/tokenUsage/updated") {
					const usage = codexUsage(
						params.tokenUsage,
						selected.model ?? selected.id,
					);
					if (usage) emit({ type: "usage", usage });
				}
				if (
					method === "item/started" &&
					!(
						params.item?.type === "mcpToolCall" &&
						isBookTool(params.item?.server, params.item?.tool, request)
					) &&
					![
						"agentMessage",
						"reasoning",
						"userMessage",
						"contextCompaction",
						"imageGeneration",
					].includes(params.item?.type)
				) {
					finish(
						new Error(
							"Stopped because an extra tool was requested in the learning-only connection.",
						),
					);
					client.close();
					return;
				}
				if (
					params.item?.type === "mcpToolCall" &&
					isBookTool(params.item.server, params.item.tool, request)
				) {
					if (method === "item/started")
						emit({
							type: "activity",
							message: bookToolActivity(
								params.item.tool,
								params.item.arguments,
							),
						});
					if (method === "item/completed") {
						if (params.item.status === "completed" && !params.item.error)
							emitBookReading(params.item.result?.content, request, emit);
						emit({ type: "activity", message: "" });
					}
				}
				if (
					method === "item/started" &&
					params.item?.type === "imageGeneration"
				)
					emit({
						type: "activity",
						message: "Creating an image. This can take a moment.",
					});
				if (
					method === "item/completed" &&
					params.item?.type === "imageGeneration"
				) {
					const item = params.item;
					if (typeof item.id !== "string" || imageItems.has(item.id)) return;
					imageItems.add(item.id);
					if (item.status !== "completed") {
						emit({ type: "activity", message: "" });
						emit({
							type: "warning",
							message:
								"The image couldn't be created. Check your Codex account limits or the message in the answer.",
						});
					} else {
						pendingImages = pendingImages.then(async () => {
							if (settled || signal.aborted) return;
							const attachment = await saveGeneratedImage(
								item.result,
								request.assetDirectory,
							);
							if (settled || signal.aborted) return;
							imageCount++;
							emit({ type: "attachment", attachment });
							emit({ type: "activity", message: "" });
						});
						void pendingImages.catch(finish);
					}
				}
				if (method === "item/agentMessage/delta") {
					text += params.delta;
					emit({ type: "delta", text: params.delta });
				}
				if (
					method === "item/completed" &&
					params.item?.type === "agentMessage" &&
					!text
				) {
					text = params.item.text ?? "";
					emit({ type: "delta", text });
				}
				if (method === "turn/completed")
					finish(
						params.turn?.status === "completed"
							? undefined
							: new Error(
									params.turn?.error?.message ?? "The Codex answer was interrupted.",
								),
					);
			};
			client
				.call("turn/start", {
					threadId: thread.thread.id,
					input: [{ type: "text", text: prompt, text_elements: [] }],
					serviceTierForTurn: "default",
				})
				.then((result) => {
					activeTurn = result.turn?.id;
				})
				.catch(finish);
		});
	} finally {
		client.close();
	}
}
