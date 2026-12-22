import {
  Compass,
  Plus,
  RefreshCw,
  Rss,
  Search,
  Trash2,
} from "lucide-react";
import { type FormEvent, useEffect, useMemo, useState } from "react";

import { apiClient, type DiscoveredFeed, type Niche, type Subscription } from "@/api";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Pagination,
  PaginationContent,
  PaginationItem,
  PaginationLink,
  PaginationNext,
  PaginationPrevious,
} from "@/components/ui/pagination";
import { Separator } from "@/components/ui/separator";
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetFooter,
  SheetHeader,
  SheetTitle,
  SheetTrigger,
} from "@/components/ui/sheet";
import { Switch } from "@/components/ui/switch";
import { cn } from "@/lib/utils";

const PAGE_SIZE = 10;

interface FeedsViewProps {
  subscriptions: Subscription[];
  sharedNiches: Niche[];
  unreadByFeed: Record<string, number>;
  onReload: () => Promise<void>;
  onNotice: (msg: string) => void;
}

export function FeedsView({
  subscriptions,
  sharedNiches,
  unreadByFeed,
  onReload,
  onNotice,
}: FeedsViewProps) {
  const [addSheetOpen, setAddSheetOpen] = useState(false);
  const [feedUrl, setFeedUrl] = useState("");
  const [category, setCategory] = useState("");
  const [autoArchive, setAutoArchive] = useState(false);
  const [discovered, setDiscovered] = useState<DiscoveredFeed[]>([]);
  const [pollingSubId, setPollingSubId] = useState<string | null>(null);
  const [searchQuery, setSearchQuery] = useState("");
  const [subPage, setSubPage] = useState(1);
  const [sharedPage, setSharedPage] = useState(1);

  const filteredSubs = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    if (!q) return subscriptions;
    return subscriptions.filter((sub) => {
      const title = (sub.custom_title ?? sub.feed.title ?? "").toLowerCase();
      return (
        title.includes(q) ||
        sub.feed.url.toLowerCase().includes(q) ||
        (sub.category ?? "").toLowerCase().includes(q)
      );
    });
  }, [subscriptions, searchQuery]);

  const totalSubPages = Math.max(1, Math.ceil(filteredSubs.length / PAGE_SIZE));
  const pagedSubs = filteredSubs.slice((subPage - 1) * PAGE_SIZE, subPage * PAGE_SIZE);

  useEffect(() => {
    setSubPage(1);
  }, [searchQuery]);

  useEffect(() => {
    if (subPage > totalSubPages) setSubPage(totalSubPages);
  }, [subPage, totalSubPages]);

  const sharedItems = useMemo(
    () =>
      sharedNiches.flatMap((niche) =>
        niche.resolved_feeds.map((feed) => ({ niche, feed })),
      ),
    [sharedNiches],
  );
  const totalSharedPages = Math.max(1, Math.ceil(sharedItems.length / PAGE_SIZE));
  const pagedShared = sharedItems.slice((sharedPage - 1) * PAGE_SIZE, sharedPage * PAGE_SIZE);

  async function handleSubscribe(e: FormEvent) {
    e.preventDefault();
    try {
      await apiClient.createSubscription({
        url: feedUrl.trim(),
        category: category.trim() || null,
        auto_archive_enabled: autoArchive,
      });
      setFeedUrl("");
      setCategory("");
      setAutoArchive(false);
      setDiscovered([]);
      setAddSheetOpen(false);
      await onReload();
      onNotice("Subscribed to feed. Worker will poll new entries shortly.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleDiscover() {
    if (!feedUrl.trim()) return;
    try {
      const results = await apiClient.discoverFeeds(feedUrl.trim());
      setDiscovered(results);
      if (results.length === 0) {
        onNotice("No RSS/Atom feed links found at that URL.");
      }
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleToggleAutoArchive(sub: Subscription, enabled: boolean) {
    try {
      await apiClient.updateSubscription(sub.id, { auto_archive_enabled: enabled });
      await onReload();
      onNotice(`Auto-PDF ${enabled ? "enabled" : "disabled"} for "${sub.custom_title ?? sub.feed.title ?? sub.feed.url}".`);
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleDelete(id: string) {
    try {
      await apiClient.deleteSubscription(id);
      await onReload();
      onNotice("Unsubscribed from feed.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handlePollNow(sub: Subscription) {
    setPollingSubId(sub.id);
    try {
      const res = await apiClient.refreshSubscription(sub.id);
      await onReload();
      if (res.status === "error") {
        onNotice(`Poll failed: ${res.error ?? "unknown error"}`);
      } else if (res.status === "not_modified") {
        onNotice("Feed is up to date (304 Not Modified).");
      } else {
        onNotice(`Polled feed: ${res.new_entries} new article(s).`);
      }
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setPollingSubId(null);
    }
  }

  return (
    <div className="space-y-6">
      <Card>
        <CardHeader className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
          <div>
            <CardTitle className="text-base">Subscriptions</CardTitle>
            <CardDescription className="text-xs">
              Feeds are deduplicated globally across users while state stays private.
            </CardDescription>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <Badge variant="secondary">{subscriptions.length} active</Badge>
            <Sheet open={addSheetOpen} onOpenChange={setAddSheetOpen}>
              <SheetTrigger asChild>
                <Button size="sm">
                  <Plus className="size-4" />
                  Add Feed
                </Button>
              </SheetTrigger>
              <SheetContent side="right" className="overflow-y-auto">
                <SheetHeader>
                  <SheetTitle>Add RSS / Atom Feed</SheetTitle>
                  <SheetDescription>
                    Paste a feed URL directly or click Discover on any website URL.
                  </SheetDescription>
                </SheetHeader>
                <form onSubmit={handleSubscribe} className="flex flex-1 flex-col gap-4">
                  <div className="space-y-1.5">
                    <Label htmlFor="feed-url">Feed or Website URL</Label>
                    <div className="flex gap-2">
                      <Input
                        id="feed-url"
                        type="url"
                        placeholder="https://hackaday.com/feed/"
                        value={feedUrl}
                        onChange={(e) => setFeedUrl(e.target.value)}
                        required
                      />
                      <Button type="button" variant="outline" size="sm" onClick={handleDiscover}>
                        <Compass className="size-4" />
                        Discover
                      </Button>
                    </div>
                  </div>

                  {discovered.length > 0 && (
                    <div className="space-y-1.5 rounded-lg border bg-muted/40 p-2.5">
                      <p className="text-xs font-medium text-muted-foreground">
                        Discovered Feeds:
                      </p>
                      {discovered.map((item) => (
                        <button
                          key={item.url}
                          type="button"
                          onClick={() => setFeedUrl(item.url)}
                          className="block w-full truncate rounded px-2 py-1 text-left text-xs hover:bg-accent cursor-pointer"
                        >
                          <strong>{item.title ?? "Feed"}</strong> — {item.url}
                        </button>
                      ))}
                    </div>
                  )}

                  <div className="space-y-1.5">
                    <Label htmlFor="feed-cat">Category (optional)</Label>
                    <Input
                      id="feed-cat"
                      placeholder="e.g. Tech, Geopolitics, Security"
                      value={category}
                      onChange={(e) => setCategory(e.target.value)}
                    />
                  </div>

                  <div className="flex items-center justify-between rounded-lg border p-3">
                    <div className="space-y-0.5">
                      <Label htmlFor="auto-arch-new">Auto-archive PDFs</Label>
                      <p className="text-xs text-muted-foreground">
                        Automatically save new entries as WeasyPrint PDFs
                      </p>
                    </div>
                    <Switch
                      id="auto-arch-new"
                      checked={autoArchive}
                      onCheckedChange={setAutoArchive}
                    />
                  </div>

                  <SheetFooter>
                    <Button
                      type="button"
                      variant="outline"
                      onClick={() => setAddSheetOpen(false)}
                    >
                      Cancel
                    </Button>
                    <Button type="submit">
                      <Plus className="size-4" />
                      Subscribe
                    </Button>
                  </SheetFooter>
                </form>
              </SheetContent>
            </Sheet>
          </div>
        </CardHeader>

        {subscriptions.length > 0 && (
          <div className="px-6 pb-4">
            <div className="relative max-w-sm">
              <Search className="pointer-events-none absolute top-2.5 left-2.5 size-4 text-muted-foreground" />
              <Input
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Search subscriptions..."
                className="h-9 pl-8 text-sm"
              />
            </div>
          </div>
        )}

        <Separator />
        <CardContent className="divide-y pt-2">
          {filteredSubs.length === 0 ? (
            <div className="flex flex-col items-center justify-center py-16 text-center text-muted-foreground">
              <Rss className="mb-3 size-7" />
              <p className="text-sm font-medium text-foreground">
                {subscriptions.length === 0 ? "No subscriptions yet" : "No matching feeds"}
              </p>
              <p className="mt-1 text-xs">
                {subscriptions.length === 0
                  ? 'Click "Add Feed" to subscribe to your first RSS/Atom source.'
                  : "Try a different search query."}
              </p>
            </div>
          ) : (
            pagedSubs.map((sub) => (
              <div
                key={sub.id}
                className="flex flex-col gap-3 py-3.5 sm:flex-row sm:items-center sm:justify-between"
              >
                <div className="min-w-0 space-y-0.5">
                  <div className="flex flex-wrap items-center gap-2">
                    <p className="truncate text-sm font-medium">
                      {sub.custom_title ?? sub.feed.title ?? sub.feed.url}
                    </p>
                    {(unreadByFeed[sub.feed_id] ?? 0) > 0 && (
                      <Badge variant="secondary">{unreadByFeed[sub.feed_id]} unread</Badge>
                    )}
                    {sub.category && <Badge variant="outline">{sub.category}</Badge>}
                    {sub.feed.failure_count > 0 && (
                      <Badge variant="destructive">failures: {sub.feed.failure_count}</Badge>
                    )}
                  </div>
                  <p className="truncate text-xs text-muted-foreground">{sub.feed.url}</p>
                </div>

                <div className="flex shrink-0 items-center gap-3">
                  <label className="flex items-center gap-2 text-xs text-muted-foreground cursor-pointer">
                    <Switch
                      checked={sub.auto_archive_enabled}
                      onCheckedChange={(checked) => handleToggleAutoArchive(sub, checked)}
                    />
                    Auto-PDF
                  </label>
                  <Button
                    size="sm"
                    variant="outline"
                    disabled={pollingSubId === sub.id}
                    onClick={() => handlePollNow(sub)}
                  >
                    <RefreshCw
                      className={cn("size-3.5", pollingSubId === sub.id && "animate-spin")}
                    />
                    Poll
                  </Button>
                  <Button
                    size="icon"
                    variant="ghost"
                    onClick={() => handleDelete(sub.id)}
                    aria-label="Unsubscribe"
                  >
                    <Trash2 className="size-4 text-muted-foreground hover:text-destructive" />
                  </Button>
                </div>
              </div>
            ))
          )}
        </CardContent>

        {totalSubPages > 1 && (
          <>
            <Separator />
            <div className="flex flex-col items-center justify-between gap-2 px-6 py-3 sm:flex-row">
              <p className="text-xs text-muted-foreground tabular-nums">
                Showing {(subPage - 1) * PAGE_SIZE + 1}–
                {Math.min(subPage * PAGE_SIZE, filteredSubs.length)} of {filteredSubs.length}
              </p>
              <Pagination className="mx-0 w-auto">
                <PaginationContent>
                  <PaginationItem>
                    <PaginationPrevious
                      disabled={subPage <= 1}
                      onClick={() => setSubPage((p) => Math.max(1, p - 1))}
                    />
                  </PaginationItem>
                  {Array.from({ length: totalSubPages }, (_, i) => i + 1).map((pageNum) => (
                    <PaginationItem key={pageNum}>
                      <PaginationLink
                        isActive={pageNum === subPage}
                        onClick={() => setSubPage(pageNum)}
                      >
                        {pageNum}
                      </PaginationLink>
                    </PaginationItem>
                  ))}
                  <PaginationItem>
                    <PaginationNext
                      disabled={subPage >= totalSubPages}
                      onClick={() => setSubPage((p) => Math.min(totalSubPages, p + 1))}
                    />
                  </PaginationItem>
                </PaginationContent>
              </Pagination>
            </div>
          </>
        )}
      </Card>

      {sharedItems.length > 0 && (
        <Card>
          <CardHeader className="flex flex-row items-center justify-between space-y-0">
            <div>
              <CardTitle className="text-base">Feeds from Shared Niches</CardTitle>
              <CardDescription className="text-xs">
                Read-only feeds accessible through niches shared with you by other users.
              </CardDescription>
            </div>
            <Badge variant="secondary">{sharedNiches.length} niches</Badge>
          </CardHeader>
          <Separator />
          <CardContent className="divide-y pt-2">
            {pagedShared.map(({ niche, feed }) => (
              <div
                key={`${niche.id}-${feed.id}`}
                className="flex flex-col gap-2 py-3 sm:flex-row sm:items-center sm:justify-between"
              >
                <div className="min-w-0 space-y-0.5">
                  <div className="flex flex-wrap items-center gap-2">
                    <p className="truncate text-sm font-medium">{feed.title ?? feed.url}</p>
                    <Badge variant="secondary">{niche.name}</Badge>
                    <Badge variant="outline" className="text-[11px]">
                      from {niche.owner_display_name ?? niche.owner_email ?? "User"}
                    </Badge>
                  </div>
                  <p className="truncate text-xs text-muted-foreground">{feed.url}</p>
                </div>
              </div>
            ))}
          </CardContent>
          {totalSharedPages > 1 && (
            <>
              <Separator />
              <div className="px-6 py-3">
                <Pagination>
                  <PaginationContent>
                    <PaginationItem>
                      <PaginationPrevious
                        disabled={sharedPage <= 1}
                        onClick={() => setSharedPage((p) => Math.max(1, p - 1))}
                      />
                    </PaginationItem>
                    {Array.from({ length: totalSharedPages }, (_, i) => i + 1).map((pageNum) => (
                      <PaginationItem key={pageNum}>
                        <PaginationLink
                          isActive={pageNum === sharedPage}
                          onClick={() => setSharedPage(pageNum)}
                        >
                          {pageNum}
                        </PaginationLink>
                      </PaginationItem>
                    ))}
                    <PaginationItem>
                      <PaginationNext
                        disabled={sharedPage >= totalSharedPages}
                        onClick={() => setSharedPage((p) => Math.min(totalSharedPages, p + 1))}
                      />
                    </PaginationItem>
                  </PaginationContent>
                </Pagination>
              </div>
            </>
          )}
        </Card>
      )}
    </div>
  );
}
