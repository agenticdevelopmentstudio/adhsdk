"use client";

// A site's Files topic, at `[<slug>, "files"]`: "Files (<name>)" over the topic's button bar
// (Upload…, Copy reference, Open and Delete…), then one full-pane table of the site's files and
// the footer under it. Images and documents the page can show or link to. The whole pane takes
// dropped files; the browser refuses a file over 25 MB or of a type outside images, PDF and text
// (./site-file-accept.ts) before it starts, and each upload is a row at the top of the table with
// its progress until it joins the list. Uploading needs an active site; Delete works in any
// state. The upload itself (one PUT of the bytes) is the data tier's. A thumbnail and Open read the
// file's bytes as the site's page does (`useSiteFileUrls`): from the public route on an active
// public site, else fetched with the bearer as a blob URL. Managers only; a member at this path sees
// the site's page.

import { useEffect, useMemo, useRef, useState, type DragEvent } from "react";
import { Copy, ExternalLink, FileText, Trash2, Upload } from "lucide-react";
import { isNotFound } from "@adh-sdk/data";
import {
  isInlineSiteFileType,
  siteRefusalCode,
  useAdhSiteMutations,
  useManagedSite,
  useManagedSiteFiles,
  type AdhManagedSite,
  type AdhSiteFile,
} from "@adh-sdk/data/adh-sites";
import { saveSiteFile, siteFileContentUrl, useSiteFileUrls } from "@adh-sdk/site-renderer/live";
import { ButtonBar, TableSkeleton } from "@adh-sdk/ui/blocks";
import { AlertModal } from "@adh-sdk/ui/components/alert-modal";
import { Button } from "@adh-sdk/ui/components/button";
import { DataTable, type DataTableColumn } from "@adh-sdk/ui/components/data-table";
import { EmptyState } from "@adh-sdk/ui/components/empty-state";
import { DialogErrorText, ErrorText } from "@adh-sdk/ui/components/error-text";
import { Progress } from "@adh-sdk/ui/components/progress";
import { useClipboard } from "@adh-sdk/ui/hooks/useClipboard";
import { formatBytes } from "@adh-sdk/ui/lib/quantities";
import { cn } from "@adh-sdk/ui/lib/utils";
import { siteDisplayName } from "./site-badges";
import { OpenSiteButton } from "./OpenSiteButton";
import { siteAddressUrl, usePageOrigin } from "./site-address";
import { SITE_FILE_ACCEPT, siteFileContentType, siteFileProblem } from "./site-file-accept";
import {
  FULL_PANE_BODY,
  FULL_PANE_TABLE,
  PaneFoot,
  PaneReadError,
  WithTitle,
} from "./site-pane-parts";
import { agoText } from "./site-time";
import { SiteTopicFrame, siteTopicTitle } from "./SiteTopicFrame";
import { MissingSite } from "./SiteViewPane";
import { useSitesContext } from "./sites-scope";

export interface SiteFilesPaneProps {
  slug: string;
}

/** Why Upload… is off, and what the footer says, on a site that is not active. */
const UPLOAD_NEEDS_ACTIVE = "Activate the site to add files";

/** One file on its way up, or one that was refused (`error` set, nothing in flight). */
interface UploadRow {
  key: number;
  name: string;
  loaded: number;
  total: number;
  controller: AbortController | null;
  error?: string;
}

/** One row of the Files table: an upload (in flight or failed) or a stored file. */
type FileRow = { id: string; kind: "upload"; upload: UploadRow } | { id: string; kind: "file"; file: AdhSiteFile };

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

/** A row's name, for its checkbox and the confirm. */
function rowName(row: FileRow): string {
  return row.kind === "file" ? fileName(row.file) : row.upload.name;
}

/** "1 file" / "3 files". */
function fileCount(n: number): string {
  return n === 1 ? "1 file" : `${n} files`;
}

/** A site's Files topic. */
export function SiteFilesPane({ slug }: SiteFilesPaneProps) {
  const { ecosystemId } = useSitesContext();
  // The frame draws from the list's row until the site's own read lands; the files are their own read.
  const query = useManagedSite(ecosystemId, slug, { frameFromList: true });
  const site = query.data;
  const missing = query.isError && isNotFound(query.error);
  if (missing) {
    return (
      <SiteTopicFrame title={siteTopicTitle("Files", slug)}>
        <MissingSite />
      </SiteTopicFrame>
    );
  }
  if (!site) {
    return (
      <SiteTopicFrame title={siteTopicTitle("Files", slug)}>
        {query.isError ? (
          <PaneReadError
            title="Couldn't load this site"
            error={query.error.message}
            onRetry={() => void query.refetch()}
          />
        ) : (
          <TableSkeleton label="Loading files" className="m-6" />
        )}
      </SiteTopicFrame>
    );
  }
  return <SiteFilesTopic site={site} />;
}

/** The Files topic of a site that has loaded. */
function SiteFilesTopic({ site }: { site: AdhManagedSite }) {
  const { ecosystemId, now, siteHandle } = useSitesContext();
  const siteUrl = siteAddressUrl(usePageOrigin(), site, siteHandle);
  const files = useManagedSiteFiles(ecosystemId, site.slug);
  const { uploadFile, deleteFile } = useAdhSiteMutations(ecosystemId);
  const { copy } = useClipboard();

  const [uploads, setUploads] = useState<UploadRow[]>([]);
  const [dragging, setDragging] = useState(false);
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [confirm, setConfirm] = useState<AdhSiteFile | null>(null);
  const nextKey = useRef(0);
  const chooser = useRef<HTMLInputElement>(null);

  // Leaving the pane cancels whatever is still going up; the server discards each aborted upload.
  const inFlight = useRef<UploadRow[]>([]);
  inFlight.current = uploads;
  useEffect(() => () => inFlight.current.forEach((row) => row.controller?.abort()), []);

  const active = site.state === "active";
  const list = files.data ?? [];
  const totalBytes = list.reduce((sum, file) => sum + file.sizeBytes, 0);
  const rows: FileRow[] = [
    ...uploads.map((upload): FileRow => ({ id: `upload:${upload.key}`, kind: "upload", upload })),
    ...list.map((file): FileRow => ({ id: file.id, kind: "file", file })),
  ];
  const current = rows.find((row) => selected.has(row.id)) ?? null;

  // The thumbnails' bytes: the public route's address, or a blob URL fetched with the bearer.
  const imageIds = useMemo(
    () => list.filter((file) => file.contentType.startsWith("image/")).map((file) => file.id),
    [list],
  );
  const target = useMemo(() => ({ kind: "manager" as const, ecosystemId, slug: site.slug }), [ecosystemId, site.slug]);
  const { fileBase, fileUrls, load } = useSiteFileUrls(target, site, imageIds);
  const thumbnail = (file: AdhSiteFile): string | undefined =>
    fileUrls[file.id] ?? (fileBase !== null ? siteFileContentUrl(fileBase, file.id) : undefined);

  /**
   * Open a file. A type that may not be shown inline (`isInlineSiteFileType`: HTML, SVG, PDF and
   * every type off the backend's allowlist) is downloaded, with no tab: the backend sends it as an
   * attachment and its blob is `application/octet-stream`, so a tab would stay blank. A type that
   * may be shown opens in a new tab: on a public site at its address; otherwise the tab opens now,
   * inside the click (a tab opened after the fetch is a popup the browser blocks), and is sent to
   * the blob URL once it loads; a blocked tab saves the file instead.
   */
  function openFile(file: AdhSiteFile) {
    if (!isInlineSiteFileType(file.contentType)) {
      if (fileBase !== null) {
        saveSiteFile(siteFileContentUrl(fileBase, file.id), fileName(file));
        return;
      }
      load(file.id).then(
        (url) => saveSiteFile(url, fileName(file)),
        (err: unknown) => console.error(`Couldn't download ${file.path}`, err),
      );
      return;
    }
    if (fileBase !== null) {
      window.open(siteFileContentUrl(fileBase, file.id), "_blank", "noopener");
      return;
    }
    const tab = window.open("", "_blank");
    if (tab) tab.opener = null;
    load(file.id).then(
      (url) => {
        if (tab && !tab.closed) tab.location.href = url;
        else saveSiteFile(url, fileName(file));
      },
      (err: unknown) => {
        tab?.close();
        console.error(`Couldn't open ${file.path}`, err);
      },
    );
  }

  const patchRow = (key: number, next: Partial<UploadRow>) =>
    setUploads((all) => all.map((row) => (row.key === key ? { ...row, ...next } : row)));
  const dropRow = (key: number) => setUploads((all) => all.filter((row) => row.key !== key));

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
    if (added.length > 0) setUploads((all) => [...added, ...all]);
  }

  function onDrop(e: DragEvent<HTMLDivElement>) {
    e.preventDefault();
    setDragging(false);
    if (active) send(Array.from(e.dataTransfer.files));
  }

  const columns: DataTableColumn<FileRow>[] = [
    {
      key: "file",
      header: "File",
      width: "minmax(12rem, 3fr)",
      render: (row) => (
        <span className="flex min-w-0 items-center gap-3">
          {row.kind === "file" && row.file.contentType.startsWith("image/") && thumbnail(row.file) ? (
            <img
              src={thumbnail(row.file)}
              alt=""
              className="size-8 shrink-0 rounded-md border border-apt-border bg-apt-surface-2 object-cover"
            />
          ) : (
            <span className="flex size-8 shrink-0 items-center justify-center rounded-md border border-apt-border bg-apt-surface-2 text-apt-text-muted">
              <FileText className="size-4" aria-hidden />
            </span>
          )}
          <span className="flex min-w-0 flex-1 flex-col">
            <span className="truncate text-apt-text">{rowName(row)}</span>
            {row.kind === "file" ? (
              <code className="truncate font-mono text-xs text-apt-text-dim">{row.file.path}</code>
            ) : row.upload.error ? (
              <ErrorText error={row.upload.error} className="text-xs" />
            ) : (
              <Progress
                value={row.upload.total > 0 ? (row.upload.loaded / row.upload.total) * 100 : 0}
                aria-label={`Uploading ${row.upload.name}`}
                className="mt-1"
              />
            )}
          </span>
        </span>
      ),
    },
    {
      key: "size",
      header: "Size",
      align: "end",
      render: (row) => (
        <span className="text-apt-text-muted tabular-nums">
          {formatBytes(row.kind === "file" ? row.file.sizeBytes : row.upload.total)}
        </span>
      ),
    },
    {
      key: "uploaded",
      header: "Uploaded",
      render: (row) => (
        <span className="text-apt-text-muted">
          {row.kind === "file" ? agoText(row.file.updatedAt, now) : row.upload.error ? "Failed" : "Uploading…"}
        </span>
      ),
    },
  ];

  const storedFile = current?.kind === "file" ? current.file : null;
  const deleteLabel =
    current?.kind === "upload" ? (current.upload.error ? "Dismiss" : "Cancel upload") : "Delete…";

  const bar = (
    <ButtonBar ariaLabel="File actions">
      <input
        ref={chooser}
        type="file"
        multiple
        accept={SITE_FILE_ACCEPT}
        disabled={!active}
        aria-label="Choose files"
        className="sr-only"
        tabIndex={-1}
        onChange={(e) => {
          if (e.target.files) send(Array.from(e.target.files));
          e.target.value = "";
        }}
      />
      <WithTitle title={active ? undefined : UPLOAD_NEEDS_ACTIVE}>
        <Button size="sm" disabled={!active} onClick={() => chooser.current?.click()}>
          <Upload data-icon="inline-start" aria-hidden />
          Upload…
        </Button>
      </WithTitle>
      <Button
        variant="outline"
        size="sm"
        disabled={!storedFile}
        onClick={() => {
          if (storedFile) void copy(storedFile.path);
        }}
      >
        <Copy data-icon="inline-start" aria-hidden />
        Copy reference
      </Button>
      <Button
        variant="outline"
        size="sm"
        disabled={!storedFile}
        onClick={() => {
          if (storedFile) openFile(storedFile);
        }}
      >
        <ExternalLink data-icon="inline-start" aria-hidden />
        Open
      </Button>
      <OpenSiteButton url={siteUrl} />
      <div className="flex-1" />
      <Button
        variant="destructive"
        size="sm"
        disabled={!current}
        onClick={() => {
          if (!current) return;
          if (current.kind === "upload") {
            if (current.upload.controller) current.upload.controller.abort();
            else dropRow(current.upload.key);
            setSelected(new Set());
            return;
          }
          deleteFile.reset();
          setConfirm(current.file);
        }}
      >
        <Trash2 data-icon="inline-start" aria-hidden />
        {deleteLabel}
      </Button>
    </ButtonBar>
  );

  return (
    <div
      className={cn("flex min-h-full min-w-0 flex-col [&>*]:flex-1", dragging && "bg-apt-surface-2 outline-2 outline-apt-gold -outline-offset-2 outline-dashed")}
      data-dragging={dragging ? "" : undefined}
      onDragOver={(e) => {
        e.preventDefault();
        if (active) setDragging(true);
      }}
      onDragLeave={(e) => {
        if (!e.currentTarget.contains(e.relatedTarget as Node | null)) setDragging(false);
      }}
      onDrop={onDrop}
    >
      <SiteTopicFrame
        title={siteTopicTitle("Files", siteDisplayName(site))}
        bar={bar}
        bodyClassName={FULL_PANE_BODY}
      >
        {files.isPending && uploads.length === 0 ? (
          <TableSkeleton label="Loading files" className="m-6" />
        ) : files.isError && uploads.length === 0 ? (
          <PaneReadError
            title="Couldn't load this site's files"
            error={files.error.message}
            onRetry={() => void files.refetch()}
          />
        ) : rows.length === 0 ? (
          <EmptyState
            className="m-6"
            title="No files yet"
            description="Upload images and documents the page can show or link to."
          />
        ) : (
          <>
            <DataTable<FileRow>
              ariaLabel="Files"
              className={FULL_PANE_TABLE}
              columns={columns}
              rows={rows}
              getRowId={(row) => row.id}
              describeRow={rowName}
              selectedIds={selected}
              onSelectionChange={setSelected}
              selectionMode="single"
              showSelectionCheckboxes
              autoSizeColumns
            />
            <PaneFoot
              parts={[
                fileCount(list.length),
                formatBytes(totalBytes),
                active ? "Drop files anywhere on this pane to upload them" : UPLOAD_NEEDS_ACTIVE,
              ]}
            />
          </>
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
            deleteFile.mutate(
              { slug: site.slug, fileId: confirm.id },
              {
                onSuccess: () => {
                  setConfirm(null);
                  setSelected(new Set());
                },
              },
            );
          }}
          onCancel={() => {
            setConfirm(null);
            deleteFile.reset();
          }}
        />
      </SiteTopicFrame>
    </div>
  );
}
