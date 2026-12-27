import {
  Archive,
  CheckCheck,
  Download,
  ExternalLink,
  Keyboard,
  Loader2,
  Mail,
  MailOpen,
  RefreshCw,
  Search,
  Star,
  Tag,
  Tags,
  X,
} from "lucide-react";
import { type FormEvent, useCallback, useEffect, useRef, useState } from "react";

import {
  apiClient,
  type Entry,
  type EntryStats,
  type Niche,
  type Subscription,
  type TagCount,
} from "@/api";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Combobox } from "@/components/ui/combobox";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { PaginationControls } from "@/components/PaginationControls";
import { ScrollArea } from "@/components/ui/scroll-area";
import { Separator } from "@/components/ui/separator";
import { Skeleton } from "@/components/ui/skeleton";
import { Switch } from "@/components/ui/switch";
import { cn } from "@/lib/utils";

const READER_PAGE_SIZE = 25;

interface ReaderViewProps {
  subscriptions: Subscription[];
  niches: Niche[];
  initialNicheId?: string;
  onClearInitialNiche?: () => void;
  stats: EntryStats;
  onStatsChange: () => Promise<void>;
  onNotice: (msg: string) => void;
}

export function ReaderView({
  subscriptions,
  niches,
  initialNicheId,
  onClearInitialNiche,
  stats,
  onStatsChange,
  onNotice,
}: ReaderViewProps) {
  const [entries, setEntries] = useState<Entry[]>([]);
  const [currentPage, setCurrentPage] = useState(1);
  const [totalCount, setTotalCount] = useState(0);
  const [loading, setLoading] = useState(true);
  const [refreshingFeed, setRefreshingFeed] = useState(false);
  const [retaggingEntryId, setRetaggingEntryId] = useState<string | null>(null);
  const [showShortcuts, setShowShortcuts] = useState(false);
  const [searchInput, setSearchInput] = useState("");
  const [activeQuery, setActiveQuery] = useState("");
  const [unreadOnly, setUnreadOnly] = useState(false);
  const [starredOnly, setStarredOnly] = useState(false);
  const [selectedFeedId, setSelectedFeedId] = useState<string>("");
  const [selectedNicheId, setSelectedNicheId] = useState<string>(initialNicheId ?? "");
  const [selectedCategory, setSelectedCategory] = useState<string>("");
  const [selectedTags, setSelectedTags] = useState<string[]>([]);
  const [tagModalOpen, setTagModalOpen] = useState(false);
  const [tagSearch, setTagSearch] = useState("");
  const [topTags, setTopTags] = useState<TagCount[]>([]);
  const [selectedEntry, setSelectedEntry] = useState<Entry | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);

  const availableCategories = Array.from(
    new Set(
      subscriptions
        .map((s) => (s.category ?? "").trim())
        .filter((c) => c.length > 0),
    ),
  ).sort((a, b) => a.localeCompare(b));

  const sharedNicheFeeds = Array.from(
    new Map(
      niches
        .filter((n) => !n.is_owner)
        .flatMap((n) => n.resolved_feeds)
        .filter((f) => !subscriptions.some((s) => s.feed_id === f.id))
        .map((f) => [f.id, f]),
    ).values(),
  ).sort((a, b) => (a.title ?? a.url).localeCompare(b.title ?? b.url));

  useEffect(() => {
    if (initialNicheId) {
      setSelectedNicheId(initialNicheId);
      onClearInitialNiche?.();
    }
  }, [initialNicheId, onClearInitialNiche]);

  const loadTags = useCallback(async () => {
    try {
      const tags = await apiClient.listEntryTags(150);
      setTopTags(tags);
    } catch {
      // ignore non-critical tag facet error
    }
  }, []);

  const fetchPage = useCallback(
    async (pageNumber: number) => {
      setLoading(true);
      try {
        const page = await apiClient.listEntries({
          limit: READER_PAGE_SIZE,
          page: pageNumber,
          feed_id: selectedFeedId || undefined,
          niche_id: selectedNicheId || undefined,
          category: selectedCategory || undefined,
          tags: selectedTags.length > 0 ? selectedTags : undefined,
          q: activeQuery || undefined,
          unread_only: unreadOnly,
          starred_only: starredOnly,
        });
        const resolvedTotal =
          page.total_count ??
          (page.has_more
            ? pageNumber * READER_PAGE_SIZE + 1
            : (pageNumber - 1) * READER_PAGE_SIZE + page.items.length);

        if (pageNumber > 1 && page.items.length === 0 && resolvedTotal > 0) {
          const lastValidPage = Math.max(1, Math.ceil(resolvedTotal / READER_PAGE_SIZE));
          if (lastValidPage < pageNumber) {
            await fetchPage(lastValidPage);
            return;
          }
        }

        setEntries(page.items);
        setCurrentPage(pageNumber);
        setTotalCount(resolvedTotal);
        if (pageNumber === 1) {
          void loadTags();
        }
      } catch (err) {
        onNotice((err as Error).message);
      } finally {
        setLoading(false);
      }
    },
    [
      selectedFeedId,
      selectedNicheId,
      selectedCategory,
      selectedTags,
      activeQuery,
      unreadOnly,
      starredOnly,
      loadTags,
      onNotice,
    ],
  );

  // Reset pagination to page 1 whenever filters or query change.
  useEffect(() => {
    void fetchPage(1);
  }, [fetchPage]);

  const totalPages = Math.max(1, Math.ceil(totalCount / READER_PAGE_SIZE));

  function handleGoToPage(pageNumber: number) {
    if (loading) return;
    const clamped = Math.min(Math.max(1, pageNumber), totalPages);
    void fetchPage(clamped);
  }

  function toggleTagFilter(tag: string) {
    setSelectedTags((prev) =>
      prev.includes(tag) ? prev.filter((t) => t !== tag) : [...prev, tag],
    );
  }

  function handleSearchSubmit(e: FormEvent) {
    e.preventDefault();
    setActiveQuery(searchInput.trim());
  }

  const handleSelectEntry = useCallback(
    async (entry: Entry) => {
      setSelectedEntry(entry);
      if (!entry.is_read) {
        const updated = { ...entry, is_read: true };
        setSelectedEntry(updated);
        setEntries((prev) => prev.map((e) => (e.id === entry.id ? updated : e)));
        try {
          await apiClient.updateEntryState(entry.id, { is_read: true });
          await onStatsChange();
        } catch (err) {
          onNotice((err as Error).message);
        }
      }
    },
    [onStatsChange, onNotice],
  );

  const handleToggleRead = useCallback(async () => {
    if (!selectedEntry) return;
    const nextRead = !selectedEntry.is_read;
    const updated = { ...selectedEntry, is_read: nextRead };
    setSelectedEntry(updated);
    setEntries((prev) => prev.map((e) => (e.id === selectedEntry.id ? updated : e)));
    try {
      await apiClient.updateEntryState(selectedEntry.id, { is_read: nextRead });
      await onStatsChange();
    } catch (err) {
      onNotice((err as Error).message);
    }
  }, [selectedEntry, onStatsChange, onNotice]);

  const handleToggleStar = useCallback(async () => {
    if (!selectedEntry) return;
    const nextStar = !selectedEntry.is_starred;
    const updated = { ...selectedEntry, is_starred: nextStar };
    setSelectedEntry(updated);
    setEntries((prev) => prev.map((e) => (e.id === selectedEntry.id ? updated : e)));
    try {
      await apiClient.updateEntryState(selectedEntry.id, { is_starred: nextStar });
      await onStatsChange();
    } catch (err) {
      onNotice((err as Error).message);
    }
  }, [selectedEntry, onStatsChange, onNotice]);

  useEffect(() => {
    function onKeyDown(e: KeyboardEvent) {
      const target = e.target as HTMLElement | null;
      const isTyping =
        target &&
        (target.tagName === "INPUT" ||
          target.tagName === "TEXTAREA" ||
          target.tagName === "SELECT" ||
          target.isContentEditable);
      if (isTyping || e.metaKey || e.ctrlKey || e.altKey) return;

      if (e.key === "/") {
        e.preventDefault();
        searchInputRef.current?.focus();
        return;
      }
      if (e.key === "?") {
        e.preventDefault();
        setShowShortcuts((v) => !v);
        return;
      }
      if (e.key === "j" || e.key === "k") {
        if (entries.length === 0) return;
        e.preventDefault();
        const currentIdx = selectedEntry
          ? entries.findIndex((item) => item.id === selectedEntry.id)
          : -1;
        const nextIdx =
          e.key === "j"
            ? Math.min(currentIdx + 1, entries.length - 1)
            : Math.max(currentIdx - 1, 0);
        const nextEntry = entries[nextIdx];
        if (nextEntry) {
          void handleSelectEntry(nextEntry);
          document
            .querySelector<HTMLButtonElement>(`[data-entry-id="${nextEntry.id}"]`)
            ?.scrollIntoView({ block: "nearest" });
        }
        return;
      }
      if (e.key === "s" && selectedEntry) {
        e.preventDefault();
        void handleToggleStar();
        return;
      }
      if (e.key === "m" && selectedEntry) {
        e.preventDefault();
        void handleToggleRead();
        return;
      }
      if ((e.key === "o" || e.key === "v") && selectedEntry?.url) {
        e.preventDefault();
        window.open(selectedEntry.url, "_blank", "noopener,noreferrer");
      }
    }

    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [entries, selectedEntry, handleSelectEntry, handleToggleStar, handleToggleRead]);

  async function handleBulkMarkRead() {
    try {
      const payload: { feed_id?: string; niche_id?: string; category?: string } = {};
      if (selectedFeedId) payload.feed_id = selectedFeedId;
      if (selectedNicheId) payload.niche_id = selectedNicheId;
      if (selectedCategory) payload.category = selectedCategory;
      const res = await apiClient.bulkMarkRead(payload);
      onNotice(`Marked ${res.updated_count} entries as read.`);
      await Promise.all([fetchPage(1), onStatsChange()]);
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleRefreshSelectedFeed() {
    const sub = subscriptions.find((s) => s.feed_id === selectedFeedId);
    if (!sub) return;
    setRefreshingFeed(true);
    try {
      const res = await apiClient.refreshSubscription(sub.id);
      if (res.status === "error") {
        onNotice(`Feed refresh failed: ${res.error ?? "unknown error"}`);
      } else {
        onNotice(
          res.status === "not_modified"
            ? "Feed is already up to date (304 Not Modified)."
            : `Polled feed: ${res.new_entries} new article(s).`,
        );
        await Promise.all([fetchPage(1), onStatsChange()]);
      }
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setRefreshingFeed(false);
    }
  }

  async function handleArchive() {
    if (!selectedEntry) return;
    try {
      const res = await apiClient.triggerArchive(selectedEntry.id);
      onNotice(`PDF archive queued (status: ${res.status}).`);
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleRetagEntry() {
    if (!selectedEntry || retaggingEntryId === selectedEntry.id) return;
    const targetId = selectedEntry.id;
    setRetaggingEntryId(targetId);
    try {
      const res = await apiClient.retagEntry(targetId);
      setSelectedEntry((prev) => (prev && prev.id === targetId ? { ...prev, tags: res.tags } : prev));
      setEntries((prev) =>
        prev.map((item) => (item.id === targetId ? { ...item, tags: res.tags } : item)),
      );
      void loadTags();
      onNotice(
        `Retagged article (${res.tags.length} tag(s)) via ${res.method_used}.`,
      );
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setRetaggingEntryId(null);
    }
  }

  async function handleDownloadPdf() {
    if (!selectedEntry) return;
    try {
      const blob = await apiClient.downloadBlob(
        `/api/v1/entries/${selectedEntry.id}/archive/download`,
      );
      const url = URL.createObjectURL(blob);
      const link = document.createElement("a");
      link.href = url;
      link.download = `ulakrss-${selectedEntry.id}.pdf`;
      link.click();
      URL.revokeObjectURL(url);
      onNotice("Downloaded archived PDF.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  const feedOptions = [
    { value: "", label: `All feeds (${stats.total_unread} unread)` },
    ...subscriptions.map((s) => {
      const count = stats.unread_by_feed[s.feed_id] ?? 0;
      const label = s.custom_title ?? s.feed.title ?? s.feed.url;
      return {
        value: s.feed_id,
        label: count > 0 ? `${label} (${count})` : label,
        keywords: [s.feed.url, s.category ?? ""],
      };
    }),
    ...sharedNicheFeeds.map((f) => {
      const count = stats.unread_by_feed[f.id] ?? 0;
      const label = f.title ?? f.url;
      return {
        value: f.id,
        label: `${label} (Shared)${count > 0 ? ` (${count})` : ""}`,
        keywords: [f.url],
      };
    }),
  ];

  const nicheOptions = [
    { value: "", label: "All niches" },
    ...niches.map((n) => ({
      value: n.id,
      label: n.is_owner ? n.name : `${n.name} (Shared)`,
    })),
  ];

  const categoryOptions = [
    { value: "", label: "All categories" },
    ...availableCategories.map((cat) => ({ value: cat, label: cat })),
  ];

  return (
    <div className="space-y-3">
      {showShortcuts && (
        <div className="flex flex-wrap items-center gap-3 rounded-lg border bg-card px-4 py-2 text-xs text-muted-foreground">
          <span className="font-medium text-foreground">Shortcuts:</span>
          <span>
            <kbd className="rounded border bg-muted px-1.5 py-0.5 font-mono">j</kbd> /{" "}
            <kbd className="rounded border bg-muted px-1.5 py-0.5 font-mono">k</kbd> next/prev
          </span>
          <span>
            <kbd className="rounded border bg-muted px-1.5 py-0.5 font-mono">s</kbd> star
          </span>
          <span>
            <kbd className="rounded border bg-muted px-1.5 py-0.5 font-mono">m</kbd> read/unread
          </span>
          <span>
            <kbd className="rounded border bg-muted px-1.5 py-0.5 font-mono">o</kbd> open original
          </span>
          <span>
            <kbd className="rounded border bg-muted px-1.5 py-0.5 font-mono">/</kbd> search
          </span>
        </div>
      )}

      <div className="grid gap-6 lg:h-[calc(100vh-7.5rem)] lg:grid-cols-[380px_1fr]">
        <Card className="flex min-h-0 flex-col gap-0 overflow-hidden py-0">
          <CardHeader className="space-y-3 p-4">
            <form onSubmit={handleSearchSubmit} className="flex gap-2">
              <div className="relative flex-1">
                <Search className="pointer-events-none absolute top-2.5 left-2.5 size-4 text-muted-foreground" />
                <Input
                  ref={searchInputRef}
                  value={searchInput}
                  onChange={(e) => setSearchInput(e.target.value)}
                  placeholder="Full-text search (press /)..."
                  className="pl-8"
                />
              </div>
              <Button type="submit" variant="secondary" size="sm" className="h-9">
                Search
              </Button>
            </form>

            <div className="flex flex-wrap items-center gap-1.5">
              <Combobox
                ariaLabel="Filter by feed"
                value={selectedFeedId}
                onValueChange={setSelectedFeedId}
                options={feedOptions}
                placeholder="All feeds"
                searchPlaceholder="Search feeds..."
                className="h-8 max-w-[210px]"
              />
              {niches.length > 0 && (
                <Combobox
                  ariaLabel="Filter by niche"
                  value={selectedNicheId}
                  onValueChange={setSelectedNicheId}
                  options={nicheOptions}
                  placeholder="All niches"
                  searchPlaceholder="Search niches..."
                  className="h-8 max-w-[155px]"
                />
              )}
              {availableCategories.length > 0 && (
                <Combobox
                  ariaLabel="Filter by category"
                  value={selectedCategory}
                  onValueChange={setSelectedCategory}
                  options={categoryOptions}
                  placeholder="All categories"
                  searchPlaceholder="Search categories..."
                  className="h-8 max-w-[150px]"
                />
              )}
              {selectedFeedId && (
                <Button
                  variant="outline"
                  size="icon"
                  className="size-8"
                  onClick={handleRefreshSelectedFeed}
                  disabled={refreshingFeed}
                  title="Poll feed now"
                >
                  <RefreshCw className={cn("size-3.5", refreshingFeed && "animate-spin")} />
                </Button>
              )}
            </div>

            <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-muted-foreground">
              <div className="flex items-center gap-3">
                <label className="flex items-center gap-1.5 cursor-pointer">
                  <Switch checked={unreadOnly} onCheckedChange={setUnreadOnly} />
                  Unread ({stats.total_unread})
                </label>
                <label className="flex items-center gap-1.5 cursor-pointer">
                  <Switch checked={starredOnly} onCheckedChange={setStarredOnly} />
                  Starred ({stats.total_starred})
                </label>
              </div>
              <div className="flex items-center gap-1">
                <Button variant="ghost" size="sm" className="h-7 px-2" onClick={handleBulkMarkRead}>
                  <CheckCheck className="size-3.5" />
                  Mark read
                </Button>
                <Button
                  variant="ghost"
                  size="icon"
                  className="size-7"
                  onClick={() => setShowShortcuts((v) => !v)}
                  title="Keyboard shortcuts (?)"
                >
                  <Keyboard className="size-3.5" />
                </Button>
              </div>
            </div>

            {(topTags.length > 0 || selectedTags.length > 0) && (
              <div className="flex flex-wrap items-center gap-1.5">
                <Button
                  type="button"
                  variant={selectedTags.length > 0 ? "secondary" : "outline"}
                  size="sm"
                  className="h-7 px-2.5 text-xs"
                  onClick={() => setTagModalOpen(true)}
                >
                  <Tag className="size-3.5" />
                  Tag Cloud
                  {selectedTags.length > 0 && (
                    <Badge variant="default" className="ml-1 px-1.5 text-[10px]">
                      {selectedTags.length}
                    </Badge>
                  )}
                </Button>
                {selectedTags.map((tag) => (
                  <Badge
                    key={tag}
                    variant="secondary"
                    className="cursor-pointer gap-1 text-[11px]"
                    onClick={() => toggleTagFilter(tag)}
                    title="Click to remove tag filter"
                  >
                    #{tag}
                    <X className="size-3" />
                  </Badge>
                ))}
                {selectedTags.length > 0 && (
                  <button
                    type="button"
                    onClick={() => setSelectedTags([])}
                    className="text-[11px] text-primary hover:underline cursor-pointer"
                  >
                    Clear
                  </button>
                )}
              </div>
            )}

            <Dialog open={tagModalOpen} onOpenChange={setTagModalOpen}>
              <DialogContent className="flex max-h-[85vh] max-w-lg flex-col overflow-hidden">
                <DialogHeader>
                  <DialogTitle className="flex items-center gap-2">
                    <Tag className="size-4" />
                    Tag Cloud Selector
                  </DialogTitle>
                  <DialogDescription>
                    Search and select multiple tags to filter articles.
                  </DialogDescription>
                </DialogHeader>
                <div className="relative">
                  <Search className="pointer-events-none absolute top-2.5 left-2.5 size-4 text-muted-foreground" />
                  <Input
                    value={tagSearch}
                    onChange={(e) => setTagSearch(e.target.value)}
                    placeholder="Filter tags..."
                    className="pl-8"
                  />
                </div>
                <ScrollArea className="max-h-64 rounded-lg border">
                  <div className="flex flex-wrap items-center gap-1.5 p-3">
                    {(() => {
                      const q = tagSearch.trim().toLowerCase();
                      const filtered = topTags.filter((t) =>
                        q ? t.tag.toLowerCase().includes(q) : true,
                      );
                      const maxCount = Math.max(1, ...topTags.map((t) => t.count));
                      if (filtered.length === 0) {
                        return (
                          <p className="w-full py-6 text-center text-xs text-muted-foreground">
                            No matching tags found.
                          </p>
                        );
                      }
                      return filtered.map((item) => {
                        const active = selectedTags.includes(item.tag);
                        const weight = item.count / maxCount;
                        const sizeClass =
                          weight > 0.66
                            ? "px-2.5 py-1 text-sm font-semibold"
                            : weight > 0.33
                              ? "px-2 py-1 text-xs font-medium"
                              : "px-2 py-0.5 text-[11px]";
                        return (
                          <button
                            key={item.tag}
                            type="button"
                            onClick={() => toggleTagFilter(item.tag)}
                            className={cn(
                              "rounded-md border transition-colors cursor-pointer",
                              sizeClass,
                              active
                                ? "border-primary bg-primary text-primary-foreground"
                                : "border-border bg-muted/40 text-foreground hover:bg-accent",
                            )}
                          >
                            #{item.tag}{" "}
                            <span className="opacity-70">({item.count})</span>
                          </button>
                        );
                      });
                    })()}
                  </div>
                </ScrollArea>
                <DialogFooter className="flex-row justify-between sm:justify-between">
                  <Button
                    type="button"
                    variant="ghost"
                    size="sm"
                    onClick={() => setSelectedTags([])}
                    disabled={selectedTags.length === 0}
                  >
                    Clear All
                  </Button>
                  <Button type="button" size="sm" onClick={() => setTagModalOpen(false)}>
                    Done ({selectedTags.length} selected)
                  </Button>
                </DialogFooter>
              </DialogContent>
            </Dialog>
          </CardHeader>
          <Separator />
          <ScrollArea className="min-h-0 flex-1 max-h-[55vh] lg:max-h-none">
            <div className="space-y-1.5 p-3">
              {loading ? (
                <div className="space-y-2 p-1">
                  <Skeleton className="h-14 w-full" />
                  <Skeleton className="h-14 w-full" />
                  <Skeleton className="h-14 w-full" />
                </div>
              ) : entries.length === 0 ? (
                <p className="py-10 text-center text-sm text-muted-foreground">
                  No articles match your current filter.
                </p>
              ) : (
                entries.map((entry) => (
                  <button
                    key={entry.id}
                    type="button"
                    data-entry-id={entry.id}
                    onClick={() => handleSelectEntry(entry)}
                    className={cn(
                      "w-full rounded-lg border px-3 py-2.5 text-left transition-colors cursor-pointer",
                      selectedEntry?.id === entry.id
                        ? "border-primary/40 bg-accent"
                        : "border-transparent hover:bg-muted/60",
                      entry.is_read && "opacity-70",
                    )}
                  >
                    <div className="flex items-start justify-between gap-2">
                      <p className="line-clamp-2 text-sm font-medium leading-snug">{entry.title}</p>
                      {entry.is_starred && (
                        <Star className="mt-0.5 size-3.5 shrink-0 fill-amber-400 text-amber-400" />
                      )}
                    </div>
                    <div className="mt-1 flex items-center gap-2 text-xs text-muted-foreground">
                      <span className="truncate">{entry.feed_title ?? "Feed"}</span>
                      <span>·</span>
                      <span className="shrink-0">
                        {new Date(entry.published_at).toLocaleDateString()}
                      </span>
                    </div>
                    {entry.tags && entry.tags.length > 0 && (
                      <div className="mt-1.5 flex flex-wrap gap-1">
                        {entry.tags.slice(0, 3).map((tag) => (
                          <Badge
                            key={tag}
                            variant={selectedTags.includes(tag) ? "default" : "secondary"}
                            className="px-1.5 py-0 text-[10px] font-normal cursor-pointer"
                            onClick={(e) => {
                              e.stopPropagation();
                              toggleTagFilter(tag);
                            }}
                          >
                            #{tag}
                          </Badge>
                        ))}
                      </div>
                    )}
                  </button>
                ))
              )}
            </div>
          </ScrollArea>
          <Separator />
          <div className="p-2">
            <PaginationControls
              currentPage={currentPage}
              totalPages={totalPages}
              totalItems={totalCount}
              pageSize={READER_PAGE_SIZE}
              onPageChange={handleGoToPage}
              disabled={loading}
              compact
            />
          </div>
        </Card>

        <Card className="flex min-h-[50vh] flex-col overflow-hidden py-0 lg:min-h-0">
          {!selectedEntry ? (
            <CardContent className="flex h-full flex-col items-center justify-center py-20 text-center text-muted-foreground">
              <p className="text-sm font-medium text-foreground">Select an article to read</p>
              <p className="mt-1 text-xs">
                Press <kbd className="rounded border bg-muted px-1 font-mono">j</kbd> to start
                reading, or <kbd className="rounded border bg-muted px-1 font-mono">?</kbd> for
                shortcuts.
              </p>
            </CardContent>
          ) : (
            <ScrollArea className="h-full min-h-0 flex-1">
              <CardHeader className="space-y-3 p-6">
                <div className="flex flex-wrap items-center gap-2">
                  <Badge variant="secondary">{selectedEntry.feed_title ?? "RSS Feed"}</Badge>
                  <span className="text-xs text-muted-foreground">
                    {selectedEntry.author ? `${selectedEntry.author} · ` : ""}
                    {new Date(selectedEntry.published_at).toLocaleString()}
                  </span>
                </div>
                <CardTitle className="text-2xl leading-snug">{selectedEntry.title}</CardTitle>
                {selectedEntry.tags && selectedEntry.tags.length > 0 && (
                  <div className="flex flex-wrap items-center gap-1.5">
                    {selectedEntry.tags.map((tag) => (
                      <Badge
                        key={tag}
                        variant={selectedTags.includes(tag) ? "default" : "outline"}
                        className="cursor-pointer text-xs font-normal"
                        onClick={() => toggleTagFilter(tag)}
                      >
                        #{tag}
                      </Badge>
                    ))}
                  </div>
                )}
                <div className="flex flex-wrap items-center gap-2 pt-1">
                  <Button variant="outline" size="sm" onClick={handleToggleRead}>
                    {selectedEntry.is_read ? (
                      <Mail className="size-3.5" />
                    ) : (
                      <MailOpen className="size-3.5" />
                    )}
                    {selectedEntry.is_read ? "Mark Unread" : "Mark Read"}
                  </Button>
                  <Button variant="outline" size="sm" onClick={handleToggleStar}>
                    <Star
                      className={cn(
                        "size-3.5",
                        selectedEntry.is_starred && "fill-amber-400 text-amber-400",
                      )}
                    />
                    {selectedEntry.is_starred ? "Starred" : "Star"}
                  </Button>
                  <Button
                    variant="outline"
                    size="sm"
                    disabled={retaggingEntryId === selectedEntry.id}
                    onClick={() => void handleRetagEntry()}
                  >
                    {retaggingEntryId === selectedEntry.id ? (
                      <Loader2 className="size-3.5 animate-spin" />
                    ) : (
                      <Tags className="size-3.5" />
                    )}
                    Retag
                  </Button>
                  <Button variant="outline" size="sm" onClick={handleArchive}>
                    <Archive className="size-3.5" />
                    Archive PDF
                  </Button>
                  <Button variant="outline" size="sm" onClick={handleDownloadPdf}>
                    <Download className="size-3.5" />
                    Download PDF
                  </Button>
                  {selectedEntry.url && (
                    <Button size="sm" asChild>
                      <a href={selectedEntry.url} target="_blank" rel="noopener noreferrer">
                        Open Original
                        <ExternalLink className="size-3.5" />
                      </a>
                    </Button>
                  )}
                </div>
              </CardHeader>
              <Separator />
              <CardContent className="p-6">
                {selectedEntry.content_html ? (
                  <div
                    className="typeset typeset-docs max-w-[37em]"
                    dangerouslySetInnerHTML={{ __html: selectedEntry.content_html }}
                  />
                ) : (
                  <div className="typeset typeset-docs max-w-[37em]">
                    <p className="whitespace-pre-wrap">{selectedEntry.content_text}</p>
                  </div>
                )}
              </CardContent>
            </ScrollArea>
          )}
        </Card>
      </div>
    </div>
  );
}
