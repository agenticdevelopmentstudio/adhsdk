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
//
// Each file says where the page shows it (adh-sites-ux-fixes 4.3): a `Shown in` column names each
// File list, File link and Image that references it (./site-file-placement.ts), and its `Edit…`
// opens the shared checkbox-list dialog (@adh-sdk/ui's CheckboxListDialog) with a row per element
// that can show it, the boxes as they are now. Save writes the layout the way the Design topic does
// (starters filled, checked with the backend, then sent as the site's document). Uploading asks the
// same question first (4.5): the chosen or dropped files open the dialog before anything is sent,
// and confirming uploads them, then applies the checked elements in one layout save once every
// upload has landed; a failed upload changes no layout. A file is shown and saved under its name
// exactly as it is: spaces, `?#%&`, accents, emoji and a leading dot included.

import { useEffect, useMemo, useRef, useState, type DragEvent } from "react";
import { Copy, ExternalLink, FileText, Trash2, Upload } from "lucide-react";
import { isNotFound } from "@adh-sdk/data";
import {
  isInlineSiteFileType,
  siteRefusalCode,
  useAdhSiteMutations,
  useManagedSite,
  useManagedSiteFiles,
  validateManagedSiteDocument,
  type AdhManagedSite,
  type AdhSiteFile,
} from "@adh-sdk/data/adh-sites";
import type { SiteDocument } from "@adh-sdk/site-renderer";
import { saveSiteFile, siteFileContentUrl, useSiteFileUrls } from "@adh-sdk/site-renderer/live";
import { ButtonBar, CheckboxListDialog, TableSkeleton } from "@adh-sdk/ui/blocks";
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
import { withSiteStarters } from "./site-document-edit";
import {
  applySitePlacement,
  hasSiteFileElements,
  newFileListRow,
  NO_FILE_ELEMENTS,
  shownIn,
  siteFilePath,
  sitePlacementRows,
  type SiteFilePlacementRow,
} from "./site-file-placement";
import { draftFromSite } from "./site-settings-form";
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
  // siteFileProblem refuses every name the synced site file path rule refuses before anything is
  // sent, so this is reached only when the site's rule and the browser's copy of it disagree.
  invalid_file_path: (name) => `The site couldn't store ${name}.`,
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

/** What `Shown in` says for a file no element references. */
export const NOT_SHOWN = "Not shown on the page";

/**
 * The Edit dialog, open: for a stored file (`edit`) or for files chosen to upload (`upload`). The
 * rows are worked out once, when it opens, from the page as it was; `added` is set once the reader
 * asked for a new File list.
 */
type Placing =
  | { mode: "edit"; file: AdhSiteFile; paths: string[]; rows: SiteFilePlacementRow[]; added: boolean }
  | { mode: "upload"; files: File[]; paths: string[]; rows: SiteFilePlacementRow[]; added: boolean };

/** "1 file" / "3 files". */
function fileCount(n: number): string {
  return n === 1 ? "1 file" : `${n} files`;
}

/** The Edit dialog's title: where a stored file is shown, or which files are about to go up. */
function placingTitle(placing: Placing | null): string {
  if (!placing) return "Where the page shows it";
  if (placing.mode === "edit") return `Where the page shows ${fileName(placing.file)}`;
  return placing.files.length === 1 ? `Upload ${placing.files[0]!.name}` : `Upload ${fileCount(placing.files.length)}`;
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
  // The page's layout comes only with the site's own read: until then (a list row framing the
  // topic) nothing can say where a file is shown, so Edit… and Upload… wait for it.
  const loaded = !query.isPlaceholderData && site.document !== undefined;
  return <SiteFilesTopic site={site} loaded={loaded} />;
}

/** The Files topic of a site that has loaded. */
function SiteFilesTopic({ site, loaded }: { site: AdhManagedSite; loaded: boolean }) {
  const { ecosystemId, now, siteHandle } = useSitesContext();
  const siteUrl = siteAddressUrl(usePageOrigin(), site, siteHandle);
  const files = useManagedSiteFiles(ecosystemId, site.slug);
  const { uploadFile, deleteFile, update } = useAdhSiteMutations(ecosystemId);
  const { copy } = useClipboard();

  const [uploads, setUploads] = useState<UploadRow[]>([]);
  const [dragging, setDragging] = useState(false);
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [confirm, setConfirm] = useState<AdhSiteFile | null>(null);
  const [placing, setPlacing] = useState<Placing | null>(null);
  const [layoutError, setLayoutError] = useState<string | null>(null);
  const nextKey = useRef(0);
  const chooser = useRef<HTMLInputElement>(null);

  // The page as the site's last read has it: what `Shown in` reads and the dialog's rows start from.
  // Every layout change applies to `latestLayout`: the newest of that read and the layout this pane
  // last saved. A save sets it to what was saved, and only a new read of the site (a new `layout`)
  // moves it again, so a change made before the save's refetch lands never starts from the page as
  // it was before the save.
  const siteDocument = site.document;
  const layout = useMemo<SiteDocument | null>(
    () => (loaded ? draftFromSite({ document: siteDocument }) : null),
    [loaded, siteDocument],
  );
  const latestLayout = useRef(layout);
  const readLayout = useRef(layout);
  if (readLayout.current !== layout) {
    readLayout.current = layout;
    latestLayout.current = layout;
  }
  // The layout saves, one at a time: each starts once the one before it has settled.
  const layoutSaves = useRef<Promise<void>>(Promise.resolve());

  // Leaving the pane cancels whatever is still going up; the server discards each aborted upload.
  const inFlight = useRef<UploadRow[]>([]);
  inFlight.current = uploads;
  useEffect(() => () => inFlight.current.forEach((row) => row.controller?.abort()), []);

  const active = site.state === "active";
  const canUpload = active && layout !== null;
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

  /**
   * Save a changed layout the way the Design topic does: required props filled with their
   * starters, checked with the backend, then sent as the site's document. Throws a sentence when
   * the check or the save fails, so the layout is left as it was. Called only by {@link changeLayout}.
   */
  async function saveLayout(next: SiteDocument): Promise<SiteDocument> {
    const toSave = withSiteStarters(next);
    let result: Awaited<ReturnType<typeof validateManagedSiteDocument>>;
    try {
      result = await validateManagedSiteDocument(ecosystemId, toSave);
    } catch (error) {
      throw new Error(error instanceof Error ? error.message : "Couldn't check the layout.");
    }
    if (!result.valid) {
      const first = result.errors?.[0]?.message;
      throw new Error(first ? `The layout can't be saved: ${first}` : "The layout can't be saved.");
    }
    await update.mutateAsync({ slug: site.slug, patch: { document: toSave } });
    return draftFromSite({ document: toSave });
  }

  /**
   * Change the layout: the one way this pane writes it. Changes run one at a time; each applies
   * `change` to the newest layout (the last one saved, or a newer read) once the one before it has
   * settled, and saves the result unless it is the very document it was given. A failed save throws
   * its sentence to this caller and leaves the next change to start from the layout as it was.
   */
  function changeLayout(change: (doc: SiteDocument) => SiteDocument): Promise<void> {
    const run = layoutSaves.current.then(async () => {
      const current = latestLayout.current;
      if (!current) return;
      const next = change(current);
      if (next === current) return;
      latestLayout.current = await saveLayout(next);
    });
    layoutSaves.current = run.catch(() => undefined);
    return run;
  }

  /** Open the dialog for a stored file: a row per element that can show it, as it is now. */
  function editFile(file: AdhSiteFile) {
    const current = latestLayout.current;
    if (!current) return;
    const paths = [file.path];
    update.reset();
    setPlacing({
      mode: "edit",
      file,
      paths,
      rows: sitePlacementRows(current, paths, file.contentType.startsWith("image/")),
      added: false,
    });
  }

  /**
   * Chosen or dropped files: a file the browser refuses is a row saying why and is never offered;
   * the rest open the dialog, one for the whole batch, before anything is sent.
   */
  function choose(chosen: Iterable<File>) {
    const current = latestLayout.current;
    if (!canUpload || !current) return;
    const refused: UploadRow[] = [];
    const accepted: File[] = [];
    for (const file of chosen) {
      const problem = siteFileProblem(file);
      if (problem) {
        refused.push({ key: nextKey.current++, name: file.name, loaded: 0, total: file.size, controller: null, error: problem });
      } else {
        accepted.push(file);
      }
    }
    if (refused.length > 0) setUploads((all) => [...refused, ...all]);
    if (accepted.length === 0) return;
    const paths = accepted.map((file) => siteFilePath(file.name));
    const isImage = accepted.length === 1 && (siteFileContentType(accepted[0]!) ?? "").startsWith("image/");
    setPlacing({ mode: "upload", files: accepted, paths, rows: sitePlacementRows(current, paths, isImage), added: false });
  }

  /** Send one file; settles with the file the site stored when it landed, null when it failed or was cancelled. */
  function sendOne(file: File): Promise<AdhSiteFile | null> {
    const key = nextKey.current++;
    const controller = new AbortController();
    setUploads((all) => [{ key, name: file.name, loaded: 0, total: file.size, controller }, ...all]);
    return uploadFile
      .mutateAsync({
        slug: site.slug,
        file,
        contentType: siteFileContentType(file),
        signal: controller.signal,
        onProgress: (loaded, total) => patchRow(key, { loaded, total }),
      })
      .then(
        (stored) => {
          dropRow(key);
          return stored;
        },
        (err: unknown) => {
          if (isAbort(err)) dropRow(key);
          else patchRow(key, { controller: null, error: uploadFailure(file.name, err) });
          return null;
        },
      );
  }

  /**
   * Upload the batch the dialog confirmed, then, once every file has landed, apply the checked
   * elements to the newest page in one layout save, under the paths the site stored them at. Nothing
   * checked changes no layout; a failed or cancelled upload in the batch leaves the layout as it was.
   */
  function uploadAndPlace(files: File[], rows: SiteFilePlacementRow[], checked: ReadonlySet<string>) {
    setLayoutError(null);
    void Promise.all(files.map(sendOne)).then(async (landed) => {
      const stored = landed.filter((file): file is AdhSiteFile => file !== null);
      if (stored.length !== files.length) return;
      const paths = stored.map((file) => file.path);
      try {
        await changeLayout((doc) => applySitePlacement(doc, paths, rows, checked));
      } catch (error) {
        setLayoutError(error instanceof Error ? error.message : "Couldn't save the layout.");
      }
    });
  }

  /** The dialog's confirm: Save for a stored file, Upload for chosen files. */
  async function confirmPlacing(checked: ReadonlySet<string>): Promise<void> {
    if (!placing) return;
    const rows = placing.added ? [...placing.rows, newFileListRow()] : placing.rows;
    if (placing.mode === "upload") {
      uploadAndPlace(placing.files, rows, checked);
      return;
    }
    // Nothing changed: no save.
    const paths = placing.paths;
    await changeLayout((doc) => applySitePlacement(doc, paths, rows, checked));
  }

  function onDrop(e: DragEvent<HTMLDivElement>) {
    e.preventDefault();
    setDragging(false);
    if (canUpload) choose(Array.from(e.dataTransfer.files));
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
      key: "shown",
      header: "Shown in",
      width: "minmax(10rem, 2fr)",
      render: (row) => {
        if (row.kind !== "file" || layout === null) return null;
        const names = shownIn(layout, row.file.path).map((element) => element.name);
        return names.length > 0 ? (
          <span className="text-apt-text">{names.join(", ")}</span>
        ) : (
          <span className="text-apt-text-dim">{NOT_SHOWN}</span>
        );
      },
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
    {
      key: "edit",
      header: <span className="sr-only">Edit</span>,
      align: "end",
      render: (row) =>
        row.kind === "file" ? (
          <Button
            variant="outline"
            size="sm"
            aria-label={`Edit… ${fileName(row.file)}`}
            disabled={layout === null}
            onClick={() => editFile(row.file)}
          >
            Edit…
          </Button>
        ) : null,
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
        disabled={!canUpload}
        aria-label="Choose files"
        className="sr-only"
        tabIndex={-1}
        onChange={(e) => {
          if (e.target.files) choose(Array.from(e.target.files));
          e.target.value = "";
        }}
      />
      <WithTitle title={active ? undefined : UPLOAD_NEEDS_ACTIVE}>
        <Button size="sm" disabled={!canUpload} onClick={() => chooser.current?.click()}>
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
        if (canUpload) setDragging(true);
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
            <ErrorText error={layoutError} className="mx-6 mt-3 text-xs" />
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

        <CheckboxListDialog
          open={placing !== null}
          title={placingTitle(placing)}
          description={
            placing && placing.paths.length > 1
              ? "Check each part of the page that should show them."
              : "Check each part of the page that should show it."
          }
          rows={placing ? (placing.added ? [...placing.rows, newFileListRow()] : placing.rows) : []}
          emptyMessage={
            layout && hasSiteFileElements(layout)
              ? placing && placing.paths.length > 1
                ? "Nothing on this page can show these files."
                : "Nothing on this page can show this file."
              : NO_FILE_ELEMENTS
          }
          extraAction={
            placing && !placing.added && placing.rows.length === 0
              ? { label: "Add a file list", onClick: () => setPlacing({ ...placing, added: true }) }
              : undefined
          }
          confirmLabel={placing?.mode === "upload" ? "Upload" : "Save"}
          busyLabel={placing?.mode === "upload" ? "Uploading…" : "Saving…"}
          failureMessage="Couldn't save the layout."
          onConfirm={confirmPlacing}
          onClose={() => setPlacing(null)}
        />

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
