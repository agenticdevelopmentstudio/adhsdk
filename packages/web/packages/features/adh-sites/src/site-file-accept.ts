// What the Files section lets a browser send before it starts an upload: images, PDF and text, up
// to 25 MB each, under a name the site file path rule takes. The server is the authority on all
// three; this only spares a doomed upload.

import { isSiteFilePath } from "@adh-sdk/site-renderer";
import { siteFilePath } from "./site-file-placement";

/** The file input's `accept`: images, PDF, text, and the text formats a browser may not type. */
export const SITE_FILE_ACCEPT = "image/*,application/pdf,text/*,.md,.csv,.json";

/** The largest file the browser sends: 25 MiB, the backend's default `limits.siteFileMaxBytes`. */
export const SITE_FILE_MAX_BYTES = 25 * 1024 * 1024;

/**
 * Extensions taken as text even when the browser gives no type, or another one (Safari gives
 * none for `.md`), each with the content type stored for it.
 */
const TEXT_EXTENSION_TYPES: Readonly<Record<string, string>> = {
  ".md": "text/markdown",
  ".csv": "text/csv",
  ".json": "application/json",
};

/** Whether the browser's own type is one the accept rules take without looking at the name. */
function acceptedBrowserType(type: string): boolean {
  return type.startsWith("image/") || type.startsWith("text/") || type === "application/pdf";
}

/** The content type an accepted text extension stands for, when `name` ends with one. */
function extensionType(name: string): string | undefined {
  const lower = name.toLowerCase();
  const ext = Object.keys(TEXT_EXTENSION_TYPES).find((e) => lower.endsWith(e));
  return ext === undefined ? undefined : TEXT_EXTENSION_TYPES[ext];
}

function acceptedType(file: Pick<File, "name" | "type">): boolean {
  return acceptedBrowserType(file.type.toLowerCase()) || extensionType(file.name) !== undefined;
}

/**
 * The content type to store `file` under: the browser's own type when the accept rules take it
 * on its own, otherwise the type its `.md`, `.csv` or `.json` extension stands for, so a file
 * accepted by name is not stored as `application/octet-stream`. `undefined` for a file the rules
 * refuse.
 */
export function siteFileContentType(file: Pick<File, "name" | "type">): string | undefined {
  if (acceptedBrowserType(file.type.toLowerCase())) return file.type;
  return extensionType(file.name);
}

/**
 * Why the browser will not send `file`, as a sentence, or `null` when it may. A name the site file
 * path rule refuses (`isSiteFilePath`: a control character, a bidirectional control, a backslash,
 * or more than 256 characters) is refused here, before the dialog opens or anything is sent, since
 * the site would refuse it with `invalid_file_path`.
 */
export function siteFileProblem(file: Pick<File, "name" | "type" | "size">): string | null {
  if (file.size > SITE_FILE_MAX_BYTES) return `${file.name} is over 25 MB.`;
  if (!acceptedType(file)) return `${file.name} isn't an image, PDF or text file.`;
  if (!isSiteFilePath(siteFilePath(file.name))) {
    return `${file.name} can't be used as a file name on a site. Rename the file and add it again.`;
  }
  return null;
}
