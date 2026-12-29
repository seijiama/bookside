import { randomUUID } from "node:crypto";
import { lstat, mkdir, writeFile } from "node:fs/promises";
import { isAbsolute, join } from "node:path";

export const maxGeneratedImageBytes = 32 * 1024 * 1024;
export const maxCodexEventBytes = 48 * 1024 * 1024;

/** Accept image bytes from the official event, never a model-supplied savedPath. */
export async function saveGeneratedImage(result: unknown, directory?: string) {
	if (!directory || !isAbsolute(directory))
		throw new Error("The image folder is missing. Update the app.");
	if (
		typeof result !== "string" ||
		result.length > Math.ceil(maxGeneratedImageBytes / 3) * 4 ||
		!result.length ||
		result.length % 4 !== 0 ||
		!/^[A-Za-z0-9+/]*={0,2}$/.test(result)
	)
		throw new Error("The generated image data can't be read.");
	const bytes = Buffer.from(result, "base64");
	if (
		bytes.length > maxGeneratedImageBytes ||
		bytes.length < 33 ||
		!bytes
			.subarray(0, 8)
			.equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])) ||
		bytes.toString("ascii", 12, 16) !== "IHDR"
	)
		throw new Error("The generated PNG image can't be read.");
	const width = bytes.readUInt32BE(16),
		height = bytes.readUInt32BE(20);
	if (!width || !height || width * height > 40_000_000)
		throw new Error("The generated image size is not supported.");
	await mkdir(directory, { recursive: true, mode: 0o700 });
	const root = await lstat(directory);
	if (!root.isDirectory() || root.isSymbolicLink())
		throw new Error("Check the image folder.");
	const id = randomUUID(),
		fileName = `${id}.png`;
	await writeFile(join(directory, fileName), bytes, {
		mode: 0o600,
		flag: "wx",
	});
	return { id, name: "Codex image", fileName, kind: "image" };
}
