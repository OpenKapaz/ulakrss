import {
  Ban,
  CalendarClock,
  ExternalLink,
  GripVertical,
  Home,
  Layers,
  Loader2,
  Pencil,
  Plus,
  RefreshCw,
  Sparkles,
  Trash2,
} from "lucide-react";
import { type FormEvent, useEffect, useRef, useState } from "react";

import {
  apiClient,
  type Dashboard,
  type DashboardSnapshot,
  type DigestCitation,
  type Subscription,
  type TagCount,
} from "@/api";
import {
  InlineCitation,
  InlineCitationCard,
  InlineCitationCardBody,
  InlineCitationCardTrigger,
  InlineCitationCarousel,
  InlineCitationCarouselContent,
  InlineCitationCarouselHeader,
  InlineCitationCarouselIndex,
  InlineCitationCarouselItem,
  InlineCitationCarouselNext,
  InlineCitationCarouselPrev,
  InlineCitationSource,
  InlineCitationText,
} from "@/components/ai-elements/inline-citation";
import { FeedCombobox } from "@/components/FeedCombobox";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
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
import { Label } from "@/components/ui/label";
import { Separator } from "@/components/ui/separator";
import { Switch } from "@/components/ui/switch";
import { Textarea } from "@/components/ui/textarea";
import { cn } from "@/lib/utils";

interface DashboardsViewProps {
  dashboards: Dashboard[];
  subscriptions: Subscription[];
  onReload: () => Promise<void>;
  onNotice: (msg: string) => void;
}

export function DashboardsView({
  dashboards,
  subscriptions,
  onReload,
  onNotice,
}: DashboardsViewProps) {
  const defaultDash =
    dashboards.find((d) => d.is_default_landing) ?? dashboards[0] ?? null;
  const [orderedDashboards, setOrderedDashboards] = useState<Dashboard[]>(dashboards);
  const [activeId, setActiveId] = useState<string | null>(defaultDash?.id ?? null);
  const [snapshots, setSnapshots] = useState<DashboardSnapshot[]>([]);
  const [activeSnapId, setActiveSnapId] = useState<string | null>(null);
  const [activeJobsByDash, setActiveJobsByDash] = useState<
    Record<string, { snapshotId: string; status: string }>
  >({});
  const [cooldownByDash, setCooldownByDash] = useState<Record<string, number>>({});
  const refreshLocksRef = useRef<Set<string>>(new Set());
  const activeIdRef = useRef<string | null>(activeId);
  const [draggedId, setDraggedId] = useState<string | null>(null);

  useEffect(() => {
    activeIdRef.current = activeId;
  }, [activeId]);

  useEffect(() => {
    setOrderedDashboards(dashboards);
  }, [dashboards]);

  useEffect(() => {
    const hasCooldown = Object.values(cooldownByDash).some((v) => v > 0);
    if (!hasCooldown) return;
    const timer = window.setTimeout(() => {
      setCooldownByDash((prev) => {
        const next: Record<string, number> = {};
        for (const [k, v] of Object.entries(prev)) {
          if (v > 1) next[k] = v - 1;
        }
        return next;
      });
    }, 1000);
    return () => window.clearTimeout(timer);
  }, [cooldownByDash]);

  useEffect(() => {
    let mounted = true;
    void apiClient
      .listQueue("active", 50)
      .then((q) => {
        if (!mounted) return;
        const next: Record<string, { snapshotId: string; status: string }> = {};
        for (const item of q.items) {
          if (item.kind === "dashboard_digest" && !next[item.target_id]) {
            next[item.target_id] = { snapshotId: item.id, status: item.status };
          }
        }
        setActiveJobsByDash((prev) => ({ ...next, ...prev }));
      })
      .catch(() => {
        // ignore transient queue hydration error
      });
    return () => {
      mounted = false;
    };
  }, []);

  // Shared Create / Edit dialog state
  const [dialogOpen, setDialogOpen] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [title, setTitle] = useState("");
  const [prompt, setPrompt] = useState("");
  const [timeframeDays, setTimeframeDays] = useState("7");
  const [selectedFeedIds, setSelectedFeedIds] = useState<string[]>([]);
  const [selectedCategories, setSelectedCategories] = useState<string[]>([]);
  const [selectedTags, setSelectedTags] = useState<string[]>([]);
  const [selectedSourceDashIds, setSelectedSourceDashIds] = useState<string[]>([]);
  const [isDefaultLanding, setIsDefaultLanding] = useState(false);
  const [customTagInput, setCustomTagInput] = useState("");
  const [availableTags, setAvailableTags] = useState<TagCount[]>([]);
  const [autoSchedule, setAutoSchedule] = useState(false);
  const [scheduleCron, setScheduleCron] = useState("0 8 * * 0");
  const [maxSnapshots, setMaxSnapshots] = useState("12");

  useEffect(() => {
    if (!activeId && orderedDashboards.length > 0) {
      const def = orderedDashboards.find((d) => d.is_default_landing) ?? orderedDashboards[0];
      setActiveId(def.id);
    } else if (activeId && !orderedDashboards.some((d) => d.id === activeId)) {
      const def = orderedDashboards.find((d) => d.is_default_landing) ?? orderedDashboards[0];
      setActiveId(def?.id ?? null);
    }
  }, [orderedDashboards, activeId]);

  useEffect(() => {
    if (!activeId) {
      setSnapshots([]);
      setActiveSnapId(null);
      return;
    }
    let cancelled = false;
    void apiClient.listSnapshots(activeId).then((page) => {
      if (cancelled) return;
      setSnapshots(page.items);
      setActiveSnapId((prev) =>
        prev && page.items.some((s) => s.id === prev) ? prev : (page.items[0]?.id ?? null),
      );
    });
    return () => {
      cancelled = true;
    };
  }, [activeId]);

  useEffect(() => {
    let active = true;
    void apiClient
      .listEntryTags(40)
      .then((tags) => {
        if (active) setAvailableTags(tags);
      })
      .catch(() => {
        // tags remain optional
      });
    return () => {
      active = false;
    };
  }, []);

  const availableCategories = Array.from(
    new Set(
      subscriptions
        .map((s) => (s.category ?? "").trim())
        .filter((c) => c.length > 0),
    ),
  ).sort((a, b) => a.localeCompare(b));

  const activeDashboard = orderedDashboards.find((d) => d.id === activeId) ?? null;
  const activeSnapshot = snapshots.find((s) => s.id === activeSnapId) ?? null;
  const digest = activeSnapshot?.content_json ?? null;

  function openCreateDialog() {
    setEditingId(null);
    setTitle("");
    setPrompt("");
    setTimeframeDays("7");
    setSelectedFeedIds([]);
    setSelectedCategories([]);
    setSelectedTags([]);
    setSelectedSourceDashIds([]);
    setIsDefaultLanding(false);
    setCustomTagInput("");
    setAutoSchedule(false);
    setScheduleCron("0 8 * * 0");
    setMaxSnapshots("12");
    setDialogOpen(true);
  }

  function openEditDialog(dashboard: Dashboard) {
    setEditingId(dashboard.id);
    setTitle(dashboard.title);
    setPrompt(dashboard.prompt);
    setTimeframeDays(String(dashboard.timeframe_days));
    setSelectedFeedIds(dashboard.feed_ids ?? []);
    setSelectedCategories(dashboard.categories ?? []);
    setSelectedTags(dashboard.tags ?? []);
    setSelectedSourceDashIds(dashboard.source_dashboard_ids ?? []);
    setIsDefaultLanding(dashboard.is_default_landing);
    setCustomTagInput("");
    setAutoSchedule(dashboard.auto_schedule_enabled);
    setScheduleCron(dashboard.schedule_cron ?? "0 8 * * 0");
    setMaxSnapshots(
      dashboard.max_archived_snapshots ? String(dashboard.max_archived_snapshots) : "12",
    );
    setDialogOpen(true);
  }

  function toggleCategorySelection(category: string) {
    setSelectedCategories((prev) =>
      prev.includes(category) ? prev.filter((c) => c !== category) : [...prev, category],
    );
  }

  function toggleTagSelection(tag: string) {
    const normalized = tag.trim().replace(/^#+/, "").toLowerCase();
    if (!normalized) return;
    setSelectedTags((prev) =>
      prev.includes(normalized) ? prev.filter((t) => t !== normalized) : [...prev, normalized],
    );
  }

  function handleAddCustomTag() {
    const normalized = customTagInput.trim().replace(/^#+/, "").toLowerCase();
    if (!normalized) return;
    if (!selectedTags.includes(normalized)) {
      setSelectedTags((prev) => [...prev, normalized]);
    }
    setCustomTagInput("");
  }

  function toggleSourceDashboard(dashId: string) {
    setSelectedSourceDashIds((prev) =>
      prev.includes(dashId) ? prev.filter((id) => id !== dashId) : [...prev, dashId],
    );
  }

  async function handleSaveDashboard(e: FormEvent) {
    e.preventDefault();
    const payload = {
      title: title.trim(),
      prompt: prompt.trim(),
      feed_ids: selectedFeedIds.length > 0 ? selectedFeedIds : null,
      categories: selectedCategories.length > 0 ? selectedCategories : null,
      tags: selectedTags.length > 0 ? selectedTags : null,
      source_dashboard_ids: selectedSourceDashIds.length > 0 ? selectedSourceDashIds : null,
      is_default_landing: isDefaultLanding,
      timeframe_days: Number(timeframeDays) || 7,
      auto_schedule_enabled: autoSchedule,
      schedule_cron: autoSchedule ? scheduleCron.trim() : null,
      max_archived_snapshots: autoSchedule && maxSnapshots ? Number(maxSnapshots) : null,
    };

    try {
      if (editingId) {
        await apiClient.updateDashboard(editingId, payload);
        setDialogOpen(false);
        await onReload();
        onNotice(`Updated dashboard "${payload.title}".`);
      } else {
        const created = await apiClient.createDashboard(payload);
        setDialogOpen(false);
        await onReload();
        setActiveId(created.id);
        onNotice(`Created dashboard "${created.title}".`);
      }
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleDelete(id: string) {
    try {
      await apiClient.deleteDashboard(id);
      await onReload();
      onNotice("Deleted dashboard.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleDeleteSnapshot(snapshotId: string) {
    if (!activeId) return;
    try {
      await apiClient.deleteSnapshot(snapshotId);
      const page = await apiClient.listSnapshots(activeId);
      setSnapshots(page.items);
      setActiveSnapId(page.items[0]?.id ?? null);
      onNotice("Deleted snapshot.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleRefresh() {
    const targetDashId = activeId;
    if (!targetDashId) return;
    if (
      refreshLocksRef.current.has(targetDashId) ||
      Boolean(activeJobsByDash[targetDashId]) ||
      (cooldownByDash[targetDashId] ?? 0) > 0
    ) {
      return;
    }
    refreshLocksRef.current.add(targetDashId);
    setCooldownByDash((prev) => ({ ...prev, [targetDashId]: 3 }));
    setActiveJobsByDash((prev) => ({
      ...prev,
      [targetDashId]: { snapshotId: "", status: "pending" },
    }));
    try {
      const targetTitle =
        orderedDashboards.find((d) => d.id === targetDashId)?.title ?? "dashboard";
      const res = await apiClient.refreshDashboard(targetDashId);
      onNotice(`Queued digest refresh for "${targetTitle}".`);
      setActiveJobsByDash((prev) => ({
        ...prev,
        [targetDashId]: { snapshotId: res.snapshot_id, status: "pending" },
      }));
      let wasCancelled = false;
      let completed = false;
      await apiClient.streamSSE(res.stream_url, { method: "GET" }, (event, data) => {
        if (event === "status" && typeof data === "object" && data && "status" in data) {
          const st = (data as { status: string }).status;
          if (st === "cancelled") {
            wasCancelled = true;
            setActiveJobsByDash((prev) => {
              const next = { ...prev };
              delete next[targetDashId];
              return next;
            });
          } else {
            setActiveJobsByDash((prev) => ({
              ...prev,
              [targetDashId]: { snapshotId: res.snapshot_id, status: st },
            }));
          }
        } else if (event === "snapshot") {
          completed = true;
          setActiveJobsByDash((prev) => {
            const next = { ...prev };
            delete next[targetDashId];
            return next;
          });
          if (activeIdRef.current === targetDashId) {
            setActiveSnapId(res.snapshot_id);
          }
        }
      });
      if (wasCancelled) {
        onNotice("Digest generation cancelled.");
      } else if (completed) {
        onNotice(`Digest updated for "${targetTitle}".`);
      }
      if (activeIdRef.current === targetDashId) {
        const page = await apiClient.listSnapshots(targetDashId);
        setSnapshots(page.items);
        setActiveSnapId(res.snapshot_id);
      }
    } catch (err) {
      setActiveJobsByDash((prev) => {
        const next = { ...prev };
        delete next[targetDashId];
        return next;
      });
      onNotice((err as Error).message);
    } finally {
      refreshLocksRef.current.delete(targetDashId);
    }
  }

  async function handleCancelRefresh() {
    if (!activeId) return;
    const job = activeJobsByDash[activeId];
    if (!job?.snapshotId) return;
    try {
      await apiClient.cancelSnapshot(job.snapshotId);
      setActiveJobsByDash((prev) => {
        const next = { ...prev };
        delete next[activeId];
        return next;
      });
      onNotice("Digest generation cancelled.");
      const page = await apiClient.listSnapshots(activeId);
      setSnapshots(page.items);
      setActiveSnapId(job.snapshotId);
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleDropReorder(targetId: string) {
    if (!draggedId || draggedId === targetId) {
      setDraggedId(null);
      return;
    }
    const fromIdx = orderedDashboards.findIndex((d) => d.id === draggedId);
    const toIdx = orderedDashboards.findIndex((d) => d.id === targetId);
    setDraggedId(null);
    if (fromIdx < 0 || toIdx < 0) return;

    const reordered = [...orderedDashboards];
    const [moved] = reordered.splice(fromIdx, 1);
    reordered.splice(toIdx, 0, moved);
    setOrderedDashboards(reordered);

    try {
      const saved = await apiClient.reorderDashboards(reordered.map((d) => d.id));
      setOrderedDashboards(saved);
      await onReload();
    } catch (err) {
      setOrderedDashboards(dashboards);
      onNotice((err as Error).message);
    }
  }

  return (
    <div className="grid gap-6 lg:grid-cols-[300px_1fr]">
      <Dialog open={dialogOpen} onOpenChange={setDialogOpen}>
        <DialogContent className="max-h-[90vh] overflow-y-auto overflow-x-hidden sm:max-w-xl">
          <DialogHeader>
            <DialogTitle>{editingId ? "Edit Smart Dashboard" : "Create Smart Dashboard"}</DialogTitle>
            <DialogDescription>
              Define a topic prompt, optional feed subset, and timeframe to synthesize briefings.
            </DialogDescription>
          </DialogHeader>
          <form onSubmit={handleSaveDashboard} className="min-w-0 space-y-4">
            <div className="space-y-1.5">
              <Label htmlFor="dash-title">Title</Label>
              <Input
                id="dash-title"
                placeholder="e.g. Hardware & Security Radar"
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                required
              />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="dash-prompt">Briefing Prompt</Label>
              <Textarea
                id="dash-prompt"
                placeholder="Summarize key stories from the last 7 days grouped by topic..."
                value={prompt}
                onChange={(e) => setPrompt(e.target.value)}
                required
              />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="dash-days">Timeframe (days)</Label>
              <Input
                id="dash-days"
                type="number"
                min={1}
                max={90}
                value={timeframeDays}
                onChange={(e) => setTimeframeDays(e.target.value)}
              />
            </div>

            {subscriptions.length > 0 && (
              <div className="space-y-2">
                <Label>
                  Scope to Feeds{" "}
                  <span className="text-xs font-normal text-muted-foreground">
                    ({selectedFeedIds.length === 0 ? "All feeds" : `${selectedFeedIds.length} selected`})
                  </span>
                </Label>
                <FeedCombobox
                  subscriptions={subscriptions}
                  selectedFeedIds={selectedFeedIds}
                  onChange={setSelectedFeedIds}
                  placeholder="All subscribed feeds (or select specific feeds)..."
                />
              </div>
            )}

            <div className="flex items-center justify-between rounded-lg border p-3">
              <div className="space-y-0.5">
                <Label htmlFor="dash-default-landing">Default Landing Dashboard</Label>
                <p className="text-xs text-muted-foreground">
                  Open this Smart Dashboard automatically when launching UlakRSS
                </p>
              </div>
              <Switch
                id="dash-default-landing"
                checked={isDefaultLanding}
                onCheckedChange={setIsDefaultLanding}
              />
            </div>

            {orderedDashboards.some((d) => d.id !== editingId) && (
              <div className="space-y-1.5">
                <Label>
                  Meta-Digest: Roll Up Selected Dashboards{" "}
                  <span className="text-xs font-normal text-muted-foreground">
                    (
                    {selectedSourceDashIds.length === 0
                      ? "Disabled — uses feed/category/tag scope"
                      : `${selectedSourceDashIds.length} selected`}
                    )
                  </span>
                </Label>
                <div className="flex max-h-28 flex-wrap gap-1.5 overflow-y-auto rounded-lg border p-2">
                  {orderedDashboards
                    .filter((d) => d.id !== editingId)
                    .map((d) => {
                      const selected = selectedSourceDashIds.includes(d.id);
                      return (
                        <button
                          key={d.id}
                          type="button"
                          onClick={() => toggleSourceDashboard(d.id)}
                          className={cn(
                            "rounded-md border px-2 py-1 text-xs transition-colors cursor-pointer",
                            selected
                              ? "border-primary bg-primary text-primary-foreground"
                              : "border-border bg-muted/40 text-foreground hover:bg-accent",
                          )}
                        >
                          {d.title}
                        </button>
                      );
                    })}
                </div>
              </div>
            )}

            <div className="flex items-center justify-between rounded-lg border p-3">
              <div className="space-y-0.5">
                <Label htmlFor="dash-cron-switch">Scheduled Archive Mode</Label>
                <p className="text-xs text-muted-foreground">
                  Opt-in cron job to archive periodic snapshots automatically
                </p>
              </div>
              <Switch
                id="dash-cron-switch"
                checked={autoSchedule}
                onCheckedChange={setAutoSchedule}
              />
            </div>
            {availableCategories.length > 0 && (
              <div className="space-y-1.5">
                <Label>
                  Scope to Categories{" "}
                  <span className="text-xs font-normal text-muted-foreground">
                    (
                    {selectedCategories.length === 0
                      ? "All categories"
                      : `${selectedCategories.length} selected`}
                    )
                  </span>
                </Label>
                <div className="flex max-h-28 flex-wrap gap-1.5 overflow-y-auto rounded-lg border p-2">
                  {availableCategories.map((cat) => {
                    const selected = selectedCategories.includes(cat);
                    return (
                      <button
                        key={cat}
                        type="button"
                        onClick={() => toggleCategorySelection(cat)}
                        className={cn(
                          "max-w-full truncate rounded-md border px-2 py-1 text-xs transition-colors cursor-pointer",
                          selected
                            ? "border-primary bg-primary text-primary-foreground"
                            : "border-border bg-muted/40 text-foreground hover:bg-accent",
                        )}
                      >
                        {cat}
                      </button>
                    );
                  })}
                </div>
              </div>
            )}

            <div className="space-y-1.5">
              <Label>
                Scope to Tags{" "}
                <span className="text-xs font-normal text-muted-foreground">
                  ({selectedTags.length === 0 ? "All tags" : `${selectedTags.length} selected`})
                </span>
              </Label>
              <div className="flex gap-2">
                <Input
                  value={customTagInput}
                  onChange={(e) => setCustomTagInput(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === "Enter") {
                      e.preventDefault();
                      handleAddCustomTag();
                    }
                  }}
                  placeholder="Add tag filter (e.g. security)"
                />
                <Button type="button" variant="outline" size="sm" onClick={handleAddCustomTag}>
                  Add
                </Button>
              </div>
              {(availableTags.length > 0 || selectedTags.length > 0) && (
                <div className="flex max-h-28 flex-wrap gap-1.5 overflow-y-auto rounded-lg border p-2">
                  {Array.from(
                    new Set([...selectedTags, ...availableTags.map((t) => t.tag)]),
                  ).map((tag) => {
                    const selected = selectedTags.includes(tag);
                    return (
                      <button
                        key={tag}
                        type="button"
                        onClick={() => toggleTagSelection(tag)}
                        className={cn(
                          "max-w-full truncate rounded-md border px-2 py-1 text-xs transition-colors cursor-pointer",
                          selected
                            ? "border-primary bg-primary text-primary-foreground"
                            : "border-border bg-muted/40 text-foreground hover:bg-accent",
                        )}
                      >
                        #{tag}
                      </button>
                    );
                  })}
                </div>
              )}
            </div>

            {autoSchedule && (
              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <Label htmlFor="dash-cron">Cron Expression</Label>
                  <Input
                    id="dash-cron"
                    value={scheduleCron}
                    onChange={(e) => setScheduleCron(e.target.value)}
                    placeholder="0 8 * * 0"
                    required
                  />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="dash-max">Keep Snapshots</Label>
                  <Input
                    id="dash-max"
                    type="number"
                    min={1}
                    max={365}
                    value={maxSnapshots}
                    onChange={(e) => setMaxSnapshots(e.target.value)}
                  />
                </div>
              </div>
            )}
            <DialogFooter>
              <Button type="button" variant="outline" onClick={() => setDialogOpen(false)}>
                Cancel
              </Button>
              <Button type="submit">{editingId ? "Save Changes" : "Create Dashboard"}</Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>

      <Card className="h-fit">
        <CardHeader className="flex flex-row items-center justify-between space-y-0 pb-3">
          <div>
            <CardTitle className="text-base">Smart Dashboards</CardTitle>
            <CardDescription className="text-xs">On-demand &amp; scheduled AI briefings</CardDescription>
          </div>
          <Button size="icon" variant="outline" onClick={openCreateDialog} aria-label="New dashboard">
            <Plus className="size-4" />
          </Button>
        </CardHeader>
        <CardContent className="space-y-1.5">
          {orderedDashboards.length === 0 ? (
            <p className="py-6 text-center text-sm text-muted-foreground">
              No dashboards yet. Click <strong>+</strong> to create one.
            </p>
          ) : (
            orderedDashboards.map((d) => {
              const job = activeJobsByDash[d.id];
              return (
                <div
                  key={d.id}
                  draggable
                  onDragStart={() => setDraggedId(d.id)}
                  onDragOver={(e) => e.preventDefault()}
                  onDrop={() => void handleDropReorder(d.id)}
                  onDragEnd={() => setDraggedId(null)}
                  className={cn(
                    "group flex items-center justify-between gap-1.5 rounded-lg border px-2.5 py-2.5 text-sm transition-colors",
                    d.id === activeId
                      ? "border-primary/40 bg-accent text-accent-foreground"
                      : "border-transparent hover:bg-muted/60",
                    draggedId === d.id && "opacity-50",
                  )}
                >
                  <GripVertical className="size-3.5 shrink-0 cursor-grab text-muted-foreground/60" />
                  <button
                    type="button"
                    onClick={() => setActiveId(d.id)}
                    className="flex min-w-0 flex-1 flex-col items-start gap-0.5 text-left cursor-pointer"
                  >
                    <span className="flex flex-wrap items-center gap-1.5 font-medium leading-snug">
                      <span className="truncate">{d.title}</span>
                      {d.is_default_landing && (
                        <Badge variant="outline" className="px-1.5 py-0 text-[10px]">
                          Default
                        </Badge>
                      )}
                      {d.source_dashboard_ids && d.source_dashboard_ids.length > 0 && (
                        <Badge variant="secondary" className="px-1.5 py-0 text-[10px]">
                          Meta
                        </Badge>
                      )}
                      {job && (
                        <Badge
                          variant={job.status === "generating" ? "default" : "secondary"}
                          className="gap-1 px-1.5 py-0 text-[10px]"
                        >
                          <Loader2 className="size-2.5 animate-spin" />
                          {job.status === "generating" ? "Generating" : "In Queue"}
                        </Badge>
                      )}
                    </span>
                    <span className="flex items-center gap-2 text-xs text-muted-foreground">
                      <span>Last {d.timeframe_days}d</span>
                      {d.feed_ids && d.feed_ids.length > 0 && (
                        <span>· {d.feed_ids.length} feed(s)</span>
                      )}
                      {d.auto_schedule_enabled && (
                        <span className="inline-flex items-center gap-1">
                          <CalendarClock className="size-3" />
                          {d.schedule_cron}
                        </span>
                      )}
                    </span>
                  </button>
                  <div className="flex items-center gap-0.5 opacity-0 transition-opacity group-hover:opacity-100">
                    <Button
                      size="icon"
                      variant="ghost"
                      className="size-7"
                      onClick={() => openEditDialog(d)}
                      aria-label={`Edit ${d.title}`}
                    >
                      <Pencil className="size-3.5 text-muted-foreground" />
                    </Button>
                    <Button
                      size="icon"
                      variant="ghost"
                      className="size-7"
                      onClick={() => handleDelete(d.id)}
                      aria-label={`Delete ${d.title}`}
                    >
                      <Trash2 className="size-3.5 text-muted-foreground hover:text-destructive" />
                    </Button>
                  </div>
                </div>
              );
            })
          )}
        </CardContent>
      </Card>

      <div className="space-y-4">
        {!activeDashboard ? (
          <Card>
            <CardContent className="flex flex-col items-center justify-center py-16 text-center">
              <Sparkles className="mb-3 size-8 text-muted-foreground" />
              <p className="font-medium">Select or create a Smart Dashboard</p>
              <p className="mt-1 max-w-md text-sm text-muted-foreground">
                Configure an AI provider in Settings, then generate grounded briefings from your
                subscribed RSS feeds on-demand or on a schedule.
              </p>
            </CardContent>
          </Card>
        ) : (
          <Card>
            <CardHeader className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
              <div className="space-y-1">
                <div className="flex flex-wrap items-center gap-2">
                  <CardTitle className="text-xl">{activeDashboard.title}</CardTitle>
                  <Badge variant="secondary">Last {activeDashboard.timeframe_days}d</Badge>
                  {activeDashboard.is_default_landing && (
                    <Badge variant="outline" className="gap-1">
                      <Home className="size-3" />
                      Default Landing
                    </Badge>
                  )}
                  {activeDashboard.source_dashboard_ids &&
                    activeDashboard.source_dashboard_ids.length > 0 && (
                      <Badge variant="secondary" className="gap-1">
                        <Layers className="size-3" />
                        Meta-Digest ({activeDashboard.source_dashboard_ids.length})
                      </Badge>
                    )}
                  {activeDashboard.feed_ids && activeDashboard.feed_ids.length > 0 && (
                    <Badge variant="outline">{activeDashboard.feed_ids.length} scoped feed(s)</Badge>
                  )}
                  {activeDashboard.categories && activeDashboard.categories.length > 0 && (
                    <Badge variant="outline">
                      Categories: {activeDashboard.categories.join(", ")}
                    </Badge>
                  )}
                  {activeDashboard.tags && activeDashboard.tags.length > 0 && (
                    <Badge variant="outline">
                      Tags: {activeDashboard.tags.map((t) => `#${t}`).join(", ")}
                    </Badge>
                  )}
                </div>
                <CardDescription>{activeDashboard.prompt}</CardDescription>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                {snapshots.length > 0 && (
                  <div className="flex items-center gap-1">
                    <Combobox
                      ariaLabel="Snapshot archive switcher"
                      value={activeSnapId ?? ""}
                      onValueChange={setActiveSnapId}
                      className="h-9 w-[230px]"
                      placeholder="Select snapshot..."
                      searchPlaceholder="Search snapshots..."
                      options={snapshots.map((s) => ({
                        value: s.id,
                        label: `${new Date(s.created_at).toLocaleString()} (${s.status})`,
                      }))}
                    />
                    {activeSnapshot && (
                      <Button
                        size="icon"
                        variant="ghost"
                        className="size-8"
                        onClick={() => handleDeleteSnapshot(activeSnapshot.id)}
                        title="Delete snapshot"
                      >
                        <Trash2 className="size-3.5 text-muted-foreground hover:text-destructive" />
                      </Button>
                    )}
                  </div>
                )}
                <Button
                  size="sm"
                  variant="outline"
                  onClick={() => openEditDialog(activeDashboard)}
                >
                  <Pencil className="size-3.5" />
                  Edit
                </Button>
                {(() => {
                  const activeJob = activeJobsByDash[activeDashboard.id];
                  const cooldown = cooldownByDash[activeDashboard.id] ?? 0;
                  const jobLabel = activeJob
                    ? activeJob.status === "generating"
                      ? "Generating..."
                      : "In Queue"
                    : null;
                  return (
                    <>
                      <Button
                        onClick={handleRefresh}
                        disabled={Boolean(activeJob) || cooldown > 0}
                        size="sm"
                        className={cn(
                          "transition-all",
                          cooldown > 0 && !activeJob && "opacity-75",
                        )}
                      >
                        {activeJob ? (
                          <Loader2 className="size-4 animate-spin" />
                        ) : (
                          <RefreshCw
                            className={cn("size-4", cooldown > 0 && "animate-spin")}
                          />
                        )}
                        {jobLabel ??
                          (cooldown > 0 ? `Cooldown ${cooldown}s` : "Refresh Digest")}
                      </Button>
                      {activeJob?.snapshotId && (
                        <Button
                          onClick={handleCancelRefresh}
                          size="sm"
                          variant="outline"
                          className="border-destructive/40 text-destructive hover:bg-destructive/10"
                        >
                          <Ban className="size-3.5" />
                          Cancel
                        </Button>
                      )}
                    </>
                  );
                })()}
              </div>
            </CardHeader>
            <Separator />
            <CardContent className="pt-6">
              {!activeSnapshot ? (
                <p className="py-10 text-center text-sm text-muted-foreground">
                  No snapshots generated yet. Click <strong>Refresh Digest</strong> to run an
                  on-demand briefing.
                </p>
              ) : activeSnapshot.status !== "completed" || !digest ? (
                <div className="rounded-lg border bg-muted/40 p-4 text-sm">
                  <div className="flex items-center gap-2 font-medium">
                    <Badge variant={activeSnapshot.status === "failed" ? "destructive" : "outline"}>
                      {activeSnapshot.status}
                    </Badge>
                    <span>Snapshot status</span>
                  </div>
                  {digest?.error && (
                    <p className="mt-2 text-xs text-destructive">{digest.error}</p>
                  )}
                </div>
              ) : (
                <article className="space-y-6">
                  <div className="space-y-1.5">
                    <h2 className="text-2xl font-semibold tracking-tight">{digest.headline}</h2>
                    <div className="flex flex-wrap items-center gap-2 text-xs text-muted-foreground">
                      {activeSnapshot.model_used && (
                        <Badge variant="outline" className="font-mono text-[11px]">
                          {activeSnapshot.model_used}
                        </Badge>
                      )}
                      {activeSnapshot.token_usage?.total_tokens !== undefined && (
                        <Badge variant="secondary" className="text-[11px]">
                          {activeSnapshot.token_usage.total_tokens.toLocaleString()} tokens
                        </Badge>
                      )}
                    </div>
                  </div>

                  {digest.key_takeaways.length > 0 && (
                    <div className="rounded-lg border bg-muted/40 p-4">
                      <h3 className="mb-2 text-xs font-semibold uppercase tracking-wider text-muted-foreground">
                        Key Takeaways
                      </h3>
                      <ul className="list-disc space-y-1.5 pl-5 text-sm">
                        {digest.key_takeaways.map((item, idx) => (
                          <li key={idx}>{item}</li>
                        ))}
                      </ul>
                    </div>
                  )}

                  <div className="grid gap-4 md:grid-cols-2">
                    {digest.sections.map((section, idx) => {
                      const citationById = new Map(
                        digest.citations.map((c) => [c.entry_id, c]),
                      );
                      const resolved: DigestCitation[] = (section.citation_entry_ids ?? [])
                        .map((id) => citationById.get(id))
                        .filter((c): c is DigestCitation => Boolean(c));
                      const sectionCitations =
                        resolved.length > 0 ? resolved : digest.citations;
                      const cleanSummary = section.summary
                        .replace(
                          /\s*\[[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\]/g,
                          "",
                        )
                        .trim();

                      return (
                        <Card key={idx} className="gap-3 py-4">
                          <CardHeader className="px-4">
                            <CardTitle className="text-base">{section.heading}</CardTitle>
                          </CardHeader>
                          <CardContent className="px-4 text-sm leading-relaxed text-muted-foreground">
                            {sectionCitations.length > 0 ? (
                              <InlineCitation>
                                <InlineCitationText>{cleanSummary}</InlineCitationText>
                                <InlineCitationCard>
                                  <InlineCitationCardTrigger
                                    sources={sectionCitations.map((c) => c.url)}
                                  />
                                  <InlineCitationCardBody>
                                    <InlineCitationCarousel>
                                      {sectionCitations.length > 1 && (
                                        <InlineCitationCarouselHeader>
                                          <InlineCitationCarouselIndex />
                                          <div className="flex items-center gap-0.5">
                                            <InlineCitationCarouselPrev />
                                            <InlineCitationCarouselNext />
                                          </div>
                                        </InlineCitationCarouselHeader>
                                      )}
                                      <InlineCitationCarouselContent>
                                        {sectionCitations.map((c) => (
                                          <InlineCitationCarouselItem key={c.entry_id}>
                                            <InlineCitationSource
                                              title={c.title}
                                              url={c.url}
                                            />
                                          </InlineCitationCarouselItem>
                                        ))}
                                      </InlineCitationCarouselContent>
                                    </InlineCitationCarousel>
                                  </InlineCitationCardBody>
                                </InlineCitationCard>
                              </InlineCitation>
                            ) : (
                              cleanSummary
                            )}
                          </CardContent>
                        </Card>
                      );
                    })}
                  </div>

                  {digest.citations.length > 0 && (
                    <div className="space-y-2 border-t pt-4">
                      <h3 className="text-xs font-semibold uppercase tracking-wider text-muted-foreground">
                        Cited Sources ({digest.citations.length})
                      </h3>
                      <div className="flex flex-wrap gap-2">
                        {digest.citations.map((c) =>
                          c.url ? (
                            <Button key={c.entry_id} variant="outline" size="sm" asChild>
                              <a href={c.url} target="_blank" rel="noopener noreferrer">
                                {c.title}
                                <ExternalLink className="size-3" />
                              </a>
                            </Button>
                          ) : (
                            <Badge key={c.entry_id} variant="secondary">
                              {c.title}
                            </Badge>
                          ),
                        )}
                      </div>
                    </div>
                  )}
                </article>
              )}
            </CardContent>
          </Card>
        )}
      </div>
    </div>
  );
}
