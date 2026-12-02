"use client";

// The settings page's Files card: images and documents the page can show or link to. A dropzone
// takes dropped or chosen files, several at once; the browser refuses a file over 25 MB or of a
// type outside images, PDF and text (./site-file-accept.ts) before it starts, and each upload is a
// row with its progress and a cancel button until it joins the table. Uploading needs an active
// site; Delete works in any state. The upload itself (start, PUT, complete) is the data tier's.

import { useEffect, useRef, useState, type DragEvent, type ReactElement } from "react";
import { FileText, Trash2, Upload, X } from "lucide-react";
import {
  siteRefusalCode,
  useAdhSiteMutations,
  useManagedSiteFiles,
  type AdhManagedSite,
  type AdhSiteFile,
} from "@adh-sdk/data/adh-sites";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { CopyButton } from "@adh-sdk/ui/components/copy-button";
import { DataTable, type DataTableColumn } from "@adh-sdk/ui/components/data-table";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { Progress } from "@adh-sdk/ui/components/progress";
import { formatBytes } from "@adh-sdk/ui/lib/quantities";
import { cn } from "@adh-sdk/ui/lib/utils";
import { SITE_FILE_ACCEPT, siteFileContentType, siteFileProblem } from "./site-file-accept";
import { useSitesContext } from "./sites-scope";

export interface SiteFilesSectionProps {
  site: AdhManagedSite;
}

/** One file on its way up, or one that was refused (`error` set, nothing in flight). */
interface UploadRow {
  key: number;
  name: string;
  loaded: number;
  total: number;
  controller: AbortController | null;
  error?: string;
}

/** The server's refusals, each as a plain sentence about the file. */
const REFUSALS: Readonly<Record<string, (name: string) => string>> = {
  file_too_large: (name) => `${name} is larger than a site allows for one file.`,
  quota_exceeded: (name) => `${name} would put this site over its storage limit.`,
  too_many_files: () => "This site already holds as many files as it can.",
  site_not_active: () => "The site isn't active. Activate it to add files.",
  invalid_file_path: (name) => `${name} has a name a site can't use. Rename it and try again.`,
};

function isAbort(err: unknown): boolean {
  return (err as { name?: unknown } | null)?.name === "AbortError";
}

/** Why an upload failed, as a sentence. */
function uploadFailure(name: string, err: unknown): string {
  const code = siteRefusalCode(err);
  const sentence = code ? REFUSALS[code] : undefined;
  if (sentence) return sentence(name);
  const message = (err as { message?: unknown } | null)?.message;
  return typeof message === "string" && message ? message : `Couldn't upload ${name}.`;
}

/** A file's name: the last segment of its `/files/<name>` path. */
function fileName(file: AdhSiteFile): string {
  return file.path.split("/").pop() || file.path;
}

/** The Files card: the dropzone, the uploads in flight, and the site's files. */
export function SiteFilesSection({ site }: SiteFilesSectionProps): ReactElement {
  const { ecosystemId } = useSitesContext();
  const files = useManagedSiteFiles(ecosystemId, site.slug);
  const { uploadFile, deleteFile } = useAdhSiteMutations(ecosystemId);

  const [uploads, setUploads] = useState<UploadRow[]>([]);
  const [dragging, setDragging] = useState(false);
  const [confirm, setConfirm] = useState<AdhSiteFile | null>(null);
  const nextKey = useRef(0);

  // Leaving the page cancels whatever is still going up; the data tier deletes the pending file.
  const inFlight = useRef<UploadRow[]>([]);
  inFlight.current = uploads;
  useEffect(() => () => inFlight.current.forEach((row) => row.controller?.abort()), []);

  const active = site.state === "active";
  const list = files.data ?? [];
  const totalBytes = list.reduce((sum, file) => sum + file.sizeBytes, 0);

  const patchRow = (key: number, next: Partial<UploadRow>) =>
    setUploads((rows) => rows.map((row) => (row.key === key ? { ...row, ...next } : row)));
  const dropRow = (key: number) => setUploads((rows) => rows.filter((row) => row.key !== key));

  function send(chosen: Iterable<File>) {
    if (!active) return;
    const added: UploadRow[] = [];
    for (const file of chosen) {
      const key = nextKey.current++;
      const problem = siteFileProblem(file);
      if (problem) {
        added.push({ key, name: file.name, loaded: 0, total: file.size, controller: null, error: problem });
        continue;
      }
      const controller = new AbortController();
      added.push({ key, name: file.name, loaded: 0, total: file.size, controller });
      uploadFile
        .mutateAsync({
          slug: site.slug,
          file,
          contentType: siteFileContentType(file),
          signal: controller.signal,
          onProgress: (loaded, total) => patchRow(key, { loaded, total }),
        })
        .then(
          () => dropRow(key),
          (err: unknown) => {
            if (isAbort(err)) dropRow(key);
            else patchRow(key, { controller: null, error: uploadFailure(file.name, err) });
          },
        );
    }
    if (added.length > 0) setUploads((rows) => [...rows, ...added]);
  }

  function onDrop(e: DragEvent<HTMLLabelElement>) {
    e.preventDefault();
    setDragging(false);
    if (active) send(Array.from(e.dataTransfer.files));
  }

  const columns: DataTableColumn<AdhSiteFile>[] = [
    {
      key: "thumb",
      header: "",
      width: "3rem",
      resizable: false,
      render: (file) =>
        file.contentType.startsWith("image/") && file.url ? (
          <img
            src={file.url}
            alt=""
            className="size-8 rounded-md border border-apt-border bg-apt-surface-2 object-cover"
          />
        ) : (
          <span className="flex size-8 items-center justify-center rounded-md border border-apt-border bg-apt-surface-2 text-apt-text-muted">
            <FileText className="size-4" aria-hidden />
          </span>
        ),
    },
    {
      key: "name",
      header: "Name",
      width: "minmax(8rem, 3fr)",
      render: (file) => (
        <span className="flex min-w-0 flex-col">
          <span className="truncate text-apt-text">{fileName(file)}</span>
          <code className="truncate font-mono text-xs text-apt-text-dim">{file.path}</code>
        </span>
      ),
    },
    {
      key: "size",
      header: "Size",
      align: "end",
      render: (file) => <span className="text-apt-text-muted tabular-nums">{formatBytes(file.sizeBytes)}</span>,
    },
    {
      key: "actions",
      header: "",
      align: "end",
      resizable: false,
      render: (file) => (
        <span className="flex items-center justify-end gap-1">
          <CopyButton getText={() => file.path} label={`Copy reference ${file.path}`} />
          <Button
            variant="ghost"
            size="icon-sm"
            title="Delete"
            aria-label={`Delete ${fileName(file)}`}
            className="text-apt-red"
            onClick={() => {
              deleteFile.reset();
              setConfirm(file);
            }}
          >
            <Trash2 aria-hidden />
          </Button>
        </span>
      ),
    },
  ];

  return (
    <section className="flex flex-col gap-3 rounded-xl border border-apt-border bg-apt-bg p-4">
      <div>
        <h3 className="text-sm font-semibold text-apt-text">Files</h3>
        <p className="text-xs text-apt-text-muted">
          Images and documents the page can show or link to.
          {files.data
            ? ` ${list.length} ${list.length === 1 ? "file" : "files"} · ${formatBytes(totalBytes)}.`
            : ""}
        </p>
      </div>

      <label
        aria-disabled={active ? undefined : true}
        data-dragging={dragging ? "" : undefined}
        onDragOver={(e) => {
          e.preventDefault();
          if (active) setDragging(true);
        }}
        onDragLeave={() => setDragging(false)}
        onDrop={onDrop}
        className={cn(
          "flex flex-col items-center gap-1 rounded-lg border border-dashed border-apt-border p-5 text-center text-sm text-apt-text-muted",
          active ? "cursor-pointer hover:border-apt-gold" : "cursor-not-allowed opacity-60",
          dragging && "border-apt-gold bg-apt-surface-2",
        )}
      >
        <input
          type="file"
          multiple
          accept={SITE_FILE_ACCEPT}
          disabled={!active}
          aria-label="Choose files"
          className="sr-only"
          onChange={(e) => {
            if (e.target.files) send(Array.from(e.target.files));
            e.target.value = "";
          }}
        />
        <Upload className="size-6 text-apt-text-dim" aria-hidden />
        {active ? (
          <>
            <span>
              Drop files here, or <span className="text-apt-gold underline-offset-2 hover:underline">choose files</span>
            </span>
            <span className="text-xs text-apt-text-dim">Images, PDF, text · up to 25 MB each</span>
          </>
        ) : (
          <span>Activate the site to add files</span>
        )}
      </label>

      {uploads.length > 0 && (
        <ul className="flex flex-col gap-2" aria-label="Uploads">
          {uploads.map((row) => (
            <li key={row.key} className="flex items-center gap-3 text-sm">
              <span className="min-w-0 flex-1">
                <span className="block truncate text-apt-text">{row.name}</span>
                {row.error ? (
                  <ErrorText error={row.error} className="text-xs" />
                ) : (
                  <Progress
                    value={row.total > 0 ? (row.loaded / row.total) * 100 : 0}
                    aria-label={`Uploading ${row.name}`}
                    className="mt-1"
                  />
                )}
              </span>
              {row.error ? (
                <Button
                  variant="ghost"
                  size="icon-sm"
                  title="Dismiss"
                  aria-label={`Dismiss ${row.name}`}
                  onClick={() => dropRow(row.key)}
                >
                  <X aria-hidden />
                </Button>
              ) : (
                <Button
                  variant="ghost"
                  size="icon-sm"
                  title="Cancel"
                  aria-label={`Cancel ${row.name}`}
                  onClick={() => row.controller?.abort()}
                >
                  <X aria-hidden />
                </Button>
              )}
            </li>
          ))}
        </ul>
      )}

      <ErrorText error={files.error?.message} className="text-xs" />
      {files.isPending ? (
        <p className="text-xs text-apt-text-dim">Loading…</p>
      ) : list.length === 0 ? (
        files.isError ? null : <p className="text-xs text-apt-text-dim">No files yet.</p>
      ) : (
        <DataTable<AdhSiteFile>
          ariaLabel="Files"
          columns={columns}
          rows={list}
          getRowId={(file) => file.id}
          autoSizeColumns
        />
      )}

      <AlertModal
        open={confirm !== null}
        destructive
        title={confirm ? `Delete ${fileName(confirm)}?` : "Delete file?"}
        description={
          <>
            Removes the file from the site. A page that shows or links to it shows nothing there.
            <DialogErrorText error={deleteFile.error?.message} />
          </>
        }
        confirmLabel="Delete"
        cancelLabel="Cancel"
        busy={deleteFile.isPending}
        onConfirm={() => {
          if (!confirm) return;
          deleteFile.mutate({ slug: site.slug, fileId: confirm.id }, { onSuccess: () => setConfirm(null) });
        }}
        onCancel={() => {
          setConfirm(null);
          deleteFile.reset();
        }}
      />
    </section>
  );
}
