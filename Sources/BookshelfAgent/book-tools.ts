import type { Emit, Request } from "./types.js";

export const bookToolNames = [
	"get_book_overview",
	"search_book",
	"read_pages",
	"get_reading_coverage",
] as const;
export const claudeBookTools = bookToolNames.map(
	(name) => `mcp__bookside__${name}`,
);

export function bookServer(request: Request) {
	const scope = request.book?.scope;
	if (!request.reading || !request.book || !scope) return undefined;
	return {
		command: request.reading.command,
		args: [
			"reading-mcp",
			request.book.id,
			scope.mode,
			String(scope.startPage),
			String(scope.endPage),
			String(request.book.page),
			String(request.book.providedCharacters ?? 0),
		],
		env: { BOOKSIDE_DATA_DIR: request.reading.directory },
	};
}

export function isBookTool(
	server: unknown,
	tool: unknown,
	request: Request,
): boolean {
	return (
		Boolean(request.reading) &&
		server === "bookside" &&
		typeof tool === "string" &&
		(bookToolNames as readonly string[]).includes(tool)
	);
}

export function bookToolActivity(tool: string, args: any): string {
	if (tool === "search_book") return "Searching the book for relevant pages.";
	if (tool === "read_pages" && Number.isInteger(args?.start_page)) {
		const end = args.end_page ?? args.start_page;
		return args.start_page === end
			? `Reading page ${end}.`
			: `Reading pages ${args.start_page}–${end}.`;
	}
	return tool === "get_reading_coverage"
		? "Checking which pages were read."
		: "Checking the table of contents.";
}

/** Only parse output belonging to an allowlisted tool call, never assistant prose. */
export function emitBookReading(
	content: unknown,
	request: Request,
	emit: Emit,
) {
	if (!Array.isArray(content)) return;
	for (const block of content) {
		if (block?.type !== "text" || typeof block.text !== "string") continue;
		let value: any;
		try {
			value = JSON.parse(block.text).reading;
		} catch {
			continue;
		}
		const scope = request.book?.scope;
		if (
			!scope ||
			value?.bookID !== request.book?.id ||
			value.scope?.startPage !== scope.startPage ||
			value.scope?.endPage !== scope.endPage ||
			value.scope?.mode !== scope.mode
		)
			continue;
		const valid = (pages: unknown) =>
			Array.isArray(pages) &&
			pages.length <= scope.endPage - scope.startPage + 1 &&
			pages.every(
				(p) =>
					Number.isInteger(p) && p >= scope.startPage && p <= scope.endPage,
			);
		if ([value.readPages, value.sourcePages, value.emptyPages].every(valid))
			emit({ type: "reading", reading: value });
	}
}
