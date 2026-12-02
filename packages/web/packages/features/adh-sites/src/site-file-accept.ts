// What the Files section lets a browser send before it starts an upload: images, PDF and text, up
// to 25 MB each. The server is the authority on both; this only spares a doomed upload.

/** The file input's `accept`: images, PDF, text, and the text formats a browser may not type. */
export const SITE_FILE_ACCEPT = "image/*,application/pdf,text/*,.md,.csv,.json";

/** The largest file the browser sends: 25 MiB, the backend's default `limits.siteFileMaxBytes`. */
export const SITE_FILE_MAX_BYTES = 25 * 1024 * 1024;

/** Extensions taken as text even when the browser gives no type, or another one. */
const TEXT_EXTENSIONS: readonly string[] = [".md", ".csv", ".json"];

function acceptedType(file: Pick<File, "name" | "type">): boolean {
  const type = file.type.toLowerCase();
  if (type.startsWith("image/") || type.startsWith("text/") || type === "application/pdf") return true;
  const name = file.name.toLowerCase();
  return TEXT_EXTENSIONS.some((ext) => name.endsWith(ext));
}

/** Why the browser will not send `file`, as a sentence, or `null` when it may. */
export function siteFileProblem(file: Pick<File, "name" | "type" | "size">): string | null {
  if (file.size > SITE_FILE_MAX_BYTES) return `${file.name} is over 25 MB.`;
  if (!acceptedType(file)) return `${file.name} isn't an image, PDF or text file.`;
  return null;
}
