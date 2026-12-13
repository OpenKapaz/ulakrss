import {
  Archive,
  ArrowLeft,
  Bot,
  ExternalLink,
  Filter,
  Loader2,
  Lock,
  Send,
  Sparkles,
  Square,
  Trash2,
  User as UserIcon,
} from "lucide-react";
import { type FormEvent, useCallback, useEffect, useRef, useState } from "react";

import {
  type AIConfig,
  apiClient,
  type ArchivedChat,
  type ArchivedChatSummary,
  type Subscription,
  type TagCount,
  type User,
} from "@/api";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardFooter,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Separator } from "@/components/ui/separator";
import { buildChatPayload, CHAT_TIMEFRAME_OPTIONS } from "@/chat";
import { cn } from "@/lib/utils";

interface ChatSource {
  entry_id: string;
  title: string;
  url: string | null;
}

interface ChatMessage {
  role: "user" | "assistant";
  content: string;
  sources?: ChatSource[];
  modelUsed?: string;
  aborted?: boolean;
}

interface ChatViewProps {
  onNotice: (msg: string) => void;
  currentUser?: User;
  subscriptions?: Subscription[];
  aiConfigs?: AIConfig[];
}

const STARTER_PROMPTS = [
  "What are the biggest stories across my feeds this week?",
  "Summarize any security advisories or software releases.",
  "What recurring themes appeared across my subscriptions recently?",
];

export function ChatView({
  onNotice,
  currentUser,
  subscriptions: initialSubs,
  aiConfigs: initialConfigs,
}: ChatViewProps) {
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [input, setInput] = useState("");
  const [streaming, setStreaming] = useState(false);
  const [timeframeDays, setTimeframeDays] = useState<number>(14);
  const [selectedFeedIds, setSelectedFeedIds] = useState<string[]>([]);
  const [selectedTags, setSelectedTags] = useState<string[]>([]);
  const [availableTags, setAvailableTags] = useState<TagCount[]>([]);
  const [selectedAiConfigId, setSelectedAiConfigId] = useState<string>("");
  const [showFilters, setShowFilters] = useState(false);
  const [subscriptions, setSubscriptions] = useState<Subscription[]>(initialSubs ?? []);
  const [aiConfigs, setAiConfigs] = useState<AIConfig[]>(initialConfigs ?? []);
  const [showArchives, setShowArchives] = useState(false);
  const [archives, setArchives] = useState<ArchivedChatSummary[]>([]);
  const [selectedArchive, setSelectedArchive] = useState<ArchivedChat | null>(null);
  const [loadingArchives, setLoadingArchives] = useState(false);
  const [archiving, setArchiving] = useState(false);
  const abortRef = useRef<AbortController | null>(null);

  const loadArchives = useCallback(async () => {
    setLoadingArchives(true);
    try {
      const list = await apiClient.listArchivedChats(50);
      setArchives(list);
    } catch {
      // keep optional
    } finally {
      setLoadingArchives(false);
    }
  }, []);

  useEffect(() => {
    void loadArchives();
  }, [loadArchives]);

  useEffect(() => {
    if (initialSubs) setSubscriptions(initialSubs);
    if (initialConfigs) setAiConfigs(initialConfigs);
  }, [initialSubs, initialConfigs]);

  useEffect(() => {
    let active = true;
    void (async () => {
      try {
        const [subs, configs, tags] = await Promise.all([
          initialSubs ? Promise.resolve(initialSubs) : apiClient.listSubscriptions(),
          initialConfigs ? Promise.resolve(initialConfigs) : apiClient.listAIConfigs(),
          apiClient.listEntryTags(24),
        ]);
        if (!active) return;
        setSubscriptions(subs);
        setAiConfigs(configs);
        setAvailableTags(tags);
      } catch {
        // Scope controls remain optional if metadata fails to load.
      }
    })();
    return () => {
      active = false;
    };
  }, [initialSubs, initialConfigs]);

  useEffect(() => {
    return () => {
      abortRef.current?.abort();
    };
  }, []);

  function toggleFeed(feedId: string) {
    setSelectedFeedIds((prev) =>
      prev.includes(feedId) ? prev.filter((id) => id !== feedId) : [...prev, feedId],
    );
  }

  function toggleTag(tag: string) {
    setSelectedTags((prev) =>
      prev.includes(tag) ? prev.filter((t) => t !== tag) : [...prev, tag],
    );
  }

  function handleStop() {
    abortRef.current?.abort();
  }

  function handleClear() {
    if (streaming) return;
    setMessages([]);
  }

  async function handleArchiveCurrentChat() {
    if (messages.length === 0 || streaming || archiving) return;
    const nonEmpty = messages.filter((m) => m.content.trim().length > 0);
    if (nonEmpty.length === 0) return;

    setArchiving(true);
    try {
      const created = await apiClient.archiveChat({
        messages: nonEmpty.map((m) => ({
          role: m.role,
          content: m.content,
          sources: m.sources ?? [],
          model_used: m.modelUsed ?? null,
        })),
        timeframe_days: timeframeDays,
        scoped_feed_ids: selectedFeedIds.length > 0 ? selectedFeedIds : null,
        scoped_tags: selectedTags.length > 0 ? selectedTags : null,
      });
      onNotice(`Archived read-only chat "${created.title}".`);
      await loadArchives();
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setArchiving(false);
    }
  }

  async function handleOpenArchive(archiveId: string) {
    try {
      const full = await apiClient.getArchivedChat(archiveId);
      setSelectedArchive(full);
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleDeleteArchive(archiveId: string) {
    try {
      await apiClient.deleteArchivedChat(archiveId);
      if (selectedArchive?.id === archiveId) {
        setSelectedArchive(null);
      }
      await loadArchives();
      onNotice("Deleted archived chat.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function submitPrompt(rawPrompt: string) {
    const prompt = rawPrompt.trim();
    if (!prompt || streaming) return;

    const isManaged = Boolean(currentUser?.ai_managed_by_admin);
    const payload = buildChatPayload({
      message: prompt,
      history: messages.map((m) => ({ role: m.role, content: m.content })),
      selectedFeedIds,
      selectedTags,
      timeframeDays,
      aiConfigId: isManaged ? null : selectedAiConfigId || null,
    });

    const controller = new AbortController();
    abortRef.current = controller;

    setInput("");
    setStreaming(true);
    setMessages((prev) => [
      ...prev,
      { role: "user", content: prompt },
      { role: "assistant", content: "", sources: [] },
    ]);

    try {
      await apiClient.streamSSE(
        "/api/v1/chat/stream",
        {
          method: "POST",
          body: JSON.stringify(payload),
          signal: controller.signal,
        },
        (event, data) => {
          if (event === "sources" && typeof data === "object" && data && "sources" in data) {
            const turnSources = (data as { sources: ChatSource[] }).sources;
            setMessages((prev) => {
              const next = [...prev];
              const last = next[next.length - 1];
              if (last && last.role === "assistant") {
                next[next.length - 1] = { ...last, sources: turnSources };
              }
              return next;
            });
          } else if (event === "delta" && typeof data === "object" && data && "content" in data) {
            const delta = String((data as { content: string }).content);
            setMessages((prev) => {
              const next = [...prev];
              const last = next[next.length - 1];
              if (last && last.role === "assistant") {
                next[next.length - 1] = { ...last, content: last.content + delta };
              }
              return next;
            });
          } else if (event === "done" && typeof data === "object" && data && "model_used" in data) {
            const used = String((data as { model_used: string }).model_used);
            setMessages((prev) => {
              const next = [...prev];
              const last = next[next.length - 1];
              if (last && last.role === "assistant") {
                next[next.length - 1] = { ...last, modelUsed: used };
              }
              return next;
            });
          } else if (event === "error" && typeof data === "object" && data && "detail" in data) {
            onNotice(String((data as { detail: string }).detail));
          }
        },
      );
    } catch (err) {
      if ((err as Error).name === "AbortError") {
        setMessages((prev) => {
          const next = [...prev];
          const last = next[next.length - 1];
          if (last && last.role === "assistant") {
            next[next.length - 1] = { ...last, aborted: true };
          }
          return next;
        });
      } else {
        onNotice((err as Error).message);
      }
    } finally {
      abortRef.current = null;
      setStreaming(false);
    }
  }

  function handleSend(e: FormEvent) {
    e.preventDefault();
    void submitPrompt(input);
  }

  return (
    <div className="grid gap-4 lg:grid-cols-[270px_1fr]">
      <Card className="h-fit">
        <CardHeader className="space-y-2 pb-3">
          <div className="flex items-center justify-between">
            <CardTitle className="flex items-center gap-1.5 text-sm">
              <Archive className="size-4" />
              Archived Chats
            </CardTitle>
            <Badge variant="secondary" className="text-[10px]">
              {archives.length}
            </Badge>
          </div>
          <Button
            type="button"
            size="sm"
            variant={!showArchives ? "default" : "outline"}
            className="w-full justify-start"
            onClick={() => {
              setShowArchives(false);
              setSelectedArchive(null);
            }}
          >
            <Bot className="size-3.5" />
            Live Ephemeral Chat
          </Button>
        </CardHeader>
        <Separator />
        <CardContent className="max-h-[460px] space-y-1.5 overflow-y-auto pt-3">
          {loadingArchives && archives.length === 0 ? (
            <div className="flex items-center justify-center py-6 text-xs text-muted-foreground">
              <Loader2 className="mr-1.5 size-3.5 animate-spin" />
              Loading...
            </div>
          ) : archives.length === 0 ? (
            <p className="py-6 text-center text-xs text-muted-foreground">
              No archived chats yet. Click <strong>Archive Chat</strong> to save a read-only copy.
            </p>
          ) : (
            archives.map((arch) => {
              const isSelected = showArchives && selectedArchive?.id === arch.id;
              return (
                <div
                  key={arch.id}
                  className={cn(
                    "group flex items-center justify-between gap-1 rounded-md border px-2.5 py-2 text-xs transition-colors",
                    isSelected
                      ? "border-primary/40 bg-accent text-accent-foreground"
                      : "border-transparent hover:bg-muted/60",
                  )}
                >
                  <button
                    type="button"
                    onClick={() => {
                      setShowArchives(true);
                      void handleOpenArchive(arch.id);
                    }}
                    className="min-w-0 flex-1 text-left cursor-pointer"
                  >
                    <p className="truncate font-medium">{arch.title}</p>
                    <p className="text-[11px] text-muted-foreground">
                      {arch.message_count} msg ·{" "}
                      {new Date(arch.created_at).toLocaleDateString()}
                    </p>
                  </button>
                  <Button
                    type="button"
                    size="icon"
                    variant="ghost"
                    className="size-6 shrink-0 opacity-0 transition-opacity group-hover:opacity-100"
                    onClick={() => void handleDeleteArchive(arch.id)}
                    aria-label={`Delete ${arch.title}`}
                  >
                    <Trash2 className="size-3 text-muted-foreground hover:text-destructive" />
                  </Button>
                </div>
              );
            })
          )}
        </CardContent>
      </Card>

      <Card className="flex flex-col">
        <CardHeader className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between space-y-0">
        <div>
          <CardTitle>Interactive News Agent Chat</CardTitle>
          <CardDescription>
            Retrieves relevant subscribed RSS entries via full-text search and streams cited answers.
          </CardDescription>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <Button
            type="button"
            variant={showArchives ? "secondary" : "outline"}
            size="sm"
            onClick={() => {
              const next = !showArchives;
              setShowArchives(next);
              if (next) void loadArchives();
            }}
          >
            <Archive className="size-3.5" />
            Archives
            {archives.length > 0 && (
              <Badge variant="secondary" className="ml-1 px-1.5 text-[10px]">
                {archives.length}
              </Badge>
            )}
          </Button>
          {!showArchives && (
            <>
              <Button
                type="button"
                variant={
                  showFilters || selectedFeedIds.length > 0 || selectedTags.length > 0
                    ? "secondary"
                    : "outline"
                }
                size="sm"
                onClick={() => setShowFilters((v) => !v)}
              >
                <Filter className="size-3.5" />
                Scope
                {selectedFeedIds.length + selectedTags.length > 0 && (
                  <Badge variant="default" className="ml-1 px-1.5 text-[10px]">
                    {selectedFeedIds.length + selectedTags.length}
                  </Badge>
                )}
              </Button>
              {messages.length > 0 && (
                <>
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    onClick={() => void handleArchiveCurrentChat()}
                    disabled={streaming || archiving}
                  >
                    {archiving ? (
                      <Loader2 className="size-3.5 animate-spin" />
                    ) : (
                      <Archive className="size-3.5" />
                    )}
                    Archive Chat
                  </Button>
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    onClick={handleClear}
                    disabled={streaming}
                    aria-label="Clear conversation"
                  >
                    <Trash2 className="size-3.5" />
                    Clear
                  </Button>
                </>
              )}
            </>
          )}
        </div>
      </CardHeader>

      {showArchives ? (
        <>
          <Separator />
          <CardContent className="min-h-[420px] space-y-4 pt-6">
            {selectedArchive ? (
              <div className="space-y-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    onClick={() => setSelectedArchive(null)}
                  >
                    <ArrowLeft className="size-3.5" />
                    Back to Archives
                  </Button>
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    className="border-destructive/40 text-destructive hover:bg-destructive/10"
                    onClick={() => void handleDeleteArchive(selectedArchive.id)}
                  >
                    <Trash2 className="size-3.5" />
                    Delete Archive
                  </Button>
                </div>

                <div className="flex items-center gap-2 rounded-lg border bg-muted/30 px-3 py-2 text-xs text-muted-foreground">
                  <Lock className="size-3.5 shrink-0" />
                  <span>
                    Read-only archive from{" "}
                    {new Date(selectedArchive.created_at).toLocaleString()} — archived chats
                    cannot be resumed as a new conversation.
                  </span>
                </div>

                <div className="space-y-3">
                  {selectedArchive.messages.map((msg, idx) => (
                    <div
                      key={idx}
                      className={cn(
                        "rounded-lg border p-3.5 text-sm",
                        msg.role === "user"
                          ? "ml-auto max-w-[85%] bg-primary/10"
                          : "mr-auto max-w-[92%] bg-muted/40",
                      )}
                    >
                      <div className="mb-1.5 flex items-center gap-1.5 text-xs font-medium text-muted-foreground">
                        {msg.role === "user" ? (
                          <UserIcon className="size-3.5" />
                        ) : (
                          <Bot className="size-3.5" />
                        )}
                        <span>{msg.role === "user" ? "You" : "UlakRSS Agent"}</span>
                        {msg.model_used && (
                          <Badge variant="outline" className="ml-1 text-[10px]">
                            {msg.model_used}
                          </Badge>
                        )}
                      </div>
                      <p className="whitespace-pre-wrap leading-relaxed">{msg.content}</p>
                      {msg.sources && msg.sources.length > 0 && (
                        <div className="mt-3 space-y-1.5 border-t pt-2.5">
                          <p className="text-[11px] font-medium uppercase tracking-wider text-muted-foreground">
                            Cited Articles ({msg.sources.length})
                          </p>
                          <div className="flex flex-wrap gap-1.5">
                            {msg.sources.map((s) =>
                              s.url ? (
                                <Button
                                  key={s.entry_id}
                                  variant="outline"
                                  size="sm"
                                  className="h-7 text-xs"
                                  asChild
                                >
                                  <a href={s.url} target="_blank" rel="noopener noreferrer">
                                    {s.title}
                                    <ExternalLink className="size-3" />
                                  </a>
                                </Button>
                              ) : (
                                <Badge key={s.entry_id} variant="secondary">
                                  {s.title}
                                </Badge>
                              ),
                            )}
                          </div>
                        </div>
                      )}
                    </div>
                  ))}
                </div>
              </div>
            ) : loadingArchives ? (
              <div className="flex items-center justify-center py-12 text-sm text-muted-foreground">
                <Loader2 className="mr-2 size-4 animate-spin" />
                Loading archived chats...
              </div>
            ) : archives.length === 0 ? (
              <div className="flex flex-col items-center justify-center py-12 text-center text-muted-foreground">
                <Archive className="mb-3 size-8" />
                <p className="text-sm font-medium text-foreground">No archived chats yet</p>
                <p className="mt-1 max-w-md text-xs">
                  Chats are ephemeral by default and disappear when cleared or refreshed. Click{" "}
                  <strong>Archive Chat</strong> during a session to save a read-only copy here.
                </p>
              </div>
            ) : (
              <div className="space-y-2">
                {archives.map((arch) => (
                  <div
                    key={arch.id}
                    className="flex items-center justify-between gap-3 rounded-lg border p-3 hover:bg-muted/30"
                  >
                    <button
                      type="button"
                      onClick={() => void handleOpenArchive(arch.id)}
                      className="min-w-0 flex-1 text-left cursor-pointer"
                    >
                      <p className="truncate text-sm font-medium">{arch.title}</p>
                      <p className="text-xs text-muted-foreground">
                        {arch.message_count} message(s) ·{" "}
                        {new Date(arch.created_at).toLocaleString()}
                      </p>
                    </button>
                    <Button
                      type="button"
                      size="icon"
                      variant="ghost"
                      className="size-8 shrink-0"
                      onClick={() => void handleDeleteArchive(arch.id)}
                      aria-label={`Delete ${arch.title}`}
                    >
                      <Trash2 className="size-3.5 text-muted-foreground hover:text-destructive" />
                    </Button>
                  </div>
                ))}
              </div>
            )}
          </CardContent>
        </>
      ) : (
        <>

      {showFilters && (
        <>
          <Separator />
          <div className="space-y-3 bg-muted/20 px-6 py-4 text-xs">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex flex-wrap items-center gap-1.5">
                <span className="font-medium text-muted-foreground">Timeframe:</span>
                {CHAT_TIMEFRAME_OPTIONS.map((days) => (
                  <Button
                    key={days}
                    type="button"
                    size="sm"
                    variant={timeframeDays === days ? "default" : "outline"}
                    className="h-7 px-2.5 text-xs"
                    onClick={() => setTimeframeDays(days)}
                  >
                    {days}d
                  </Button>
                ))}
              </div>

              {currentUser?.ai_managed_by_admin ? (
                <Badge variant="secondary">
                  Managed AI: {currentUser.effective_ai_label ?? "Admin Default"}
                </Badge>
              ) : (
                aiConfigs.length > 0 && (
                  <div className="flex items-center gap-2">
                    <label
                      htmlFor="chat-model-select"
                      className="font-medium text-muted-foreground"
                    >
                      Model:
                    </label>
                    <select
                      id="chat-model-select"
                      value={selectedAiConfigId}
                      onChange={(e) => setSelectedAiConfigId(e.target.value)}
                      className="h-7 rounded-md border bg-background px-2 text-xs"
                    >
                      <option value="">
                        Default ({aiConfigs[0]?.provider}/{aiConfigs[0]?.model_name})
                      </option>
                      {aiConfigs.map((cfg) => (
                        <option key={cfg.id} value={cfg.id}>
                          {cfg.provider} / {cfg.model_name}
                        </option>
                      ))}
                    </select>
                  </div>
                )
              )}
            </div>

            {availableTags.length > 0 && (
              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <span className="font-medium text-muted-foreground">
                    Filter Tags (
                    {selectedTags.length === 0 ? "All topics" : `${selectedTags.length} selected`}):
                  </span>
                  {selectedTags.length > 0 && (
                    <button
                      type="button"
                      onClick={() => setSelectedTags([])}
                      className="text-xs text-primary hover:underline cursor-pointer"
                    >
                      Clear tags
                    </button>
                  )}
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {availableTags.map((item) => {
                    const active = selectedTags.includes(item.tag);
                    return (
                      <button
                        key={item.tag}
                        type="button"
                        onClick={() => toggleTag(item.tag)}
                        className={cn(
                          "rounded-md border px-2 py-0.5 text-xs transition-colors cursor-pointer",
                          active
                            ? "border-primary bg-primary text-primary-foreground"
                            : "bg-background text-muted-foreground hover:text-foreground",
                        )}
                      >
                        #{item.tag} ({item.count})
                      </button>
                    );
                  })}
                </div>
              </div>
            )}

            {subscriptions.length > 0 && (
              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <span className="font-medium text-muted-foreground">
                    Filter Feeds ({selectedFeedIds.length === 0 ? "All subscribed" : `${selectedFeedIds.length} selected`}):
                  </span>
                  {selectedFeedIds.length > 0 && (
                    <button
                      type="button"
                      onClick={() => setSelectedFeedIds([])}
                      className="text-xs text-primary hover:underline cursor-pointer"
                    >
                      Reset to all feeds
                    </button>
                  )}
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {subscriptions.map((sub) => {
                    const active = selectedFeedIds.includes(sub.feed_id);
                    const label = sub.custom_title || sub.feed.title || sub.feed.url;
                    return (
                      <button
                        key={sub.id}
                        type="button"
                        onClick={() => toggleFeed(sub.feed_id)}
                        className={cn(
                          "rounded-md border px-2 py-1 text-xs transition-colors cursor-pointer",
                          active
                            ? "border-primary bg-primary text-primary-foreground"
                            : "bg-background text-muted-foreground hover:text-foreground",
                        )}
                      >
                        {label}
                      </button>
                    );
                  })}
                </div>
              </div>
            )}
          </div>
        </>
      )}

      <Separator />
      <CardContent className="min-h-[420px] space-y-4 pt-6">
        {messages.length === 0 ? (
          <div className="flex flex-col items-center justify-center py-12 text-center text-muted-foreground">
            <Bot className="mb-3 size-8" />
            <p className="text-sm font-medium text-foreground">Ask anything about your feeds</p>
            <p className="mt-1 max-w-md text-xs">
              Searching across{" "}
              {selectedFeedIds.length === 0
                ? "all subscribed feeds"
                : `${selectedFeedIds.length} selected feed(s)`}{" "}
              from the last {timeframeDays} days.
            </p>
            <div className="mt-5 flex max-w-xl flex-wrap justify-center gap-2">
              {STARTER_PROMPTS.map((starter) => (
                <Button
                  key={starter}
                  type="button"
                  variant="outline"
                  size="sm"
                  className="h-auto py-1.5 text-xs"
                  onClick={() => void submitPrompt(starter)}
                >
                  <Sparkles className="size-3" />
                  {starter}
                </Button>
              ))}
            </div>
          </div>
        ) : (
          messages.map((msg, idx) => (
            <div
              key={idx}
              className={cn(
                "space-y-3 rounded-lg border p-3.5 text-sm",
                msg.role === "user" ? "bg-muted/40" : "bg-card",
              )}
            >
              <div className="flex gap-3">
                <div className="mt-0.5 flex size-7 shrink-0 items-center justify-center rounded-md border bg-background">
                  {msg.role === "user" ? (
                    <UserIcon className="size-4" />
                  ) : (
                    <Bot className="size-4" />
                  )}
                </div>
                <div className="min-w-0 flex-1 space-y-2">
                  <div className="whitespace-pre-wrap leading-relaxed">
                    {msg.content ||
                      (streaming && idx === messages.length - 1
                        ? "Thinking..."
                        : msg.aborted
                          ? "(Generation stopped)"
                          : "")}
                  </div>
                  {(msg.modelUsed || msg.aborted) && (
                    <div className="flex flex-wrap items-center gap-1.5">
                      {msg.modelUsed && (
                        <Badge variant="secondary" className="text-[10px]">
                          {msg.modelUsed}
                        </Badge>
                      )}
                      {msg.aborted && (
                        <Badge variant="outline" className="text-[10px]">
                          Stopped
                        </Badge>
                      )}
                    </div>
                  )}
                </div>
              </div>

              {msg.role === "assistant" && msg.sources && msg.sources.length > 0 && (
                <div className="rounded-md border bg-muted/30 p-2.5">
                  <p className="mb-2 text-[11px] font-semibold uppercase tracking-wider text-muted-foreground">
                    Retrieved Context Articles ({msg.sources.length})
                  </p>
                  <div className="flex flex-wrap gap-1.5">
                    {msg.sources.map((s) =>
                      s.url ? (
                        <Button key={s.entry_id} variant="outline" size="sm" className="h-7 text-xs" asChild>
                          <a href={s.url} target="_blank" rel="noopener noreferrer">
                            {s.title}
                            <ExternalLink className="size-3" />
                          </a>
                        </Button>
                      ) : (
                        <Badge key={s.entry_id} variant="secondary">
                          {s.title}
                        </Badge>
                      ),
                    )}
                  </div>
                </div>
              )}
            </div>
          ))
        )}
      </CardContent>
      <Separator />
      <CardFooter className="pt-4">
        <form onSubmit={handleSend} className="flex w-full gap-2">
          <Input
            value={input}
            onChange={(e) => setInput(e.target.value)}
            placeholder="Ask a question across your subscribed RSS feeds..."
            disabled={streaming}
          />
          {streaming ? (
            <Button type="button" variant="destructive" onClick={handleStop}>
              <Square className="size-3.5" />
              Stop
            </Button>
          ) : (
            <Button type="submit" disabled={!input.trim()}>
              <Send className="size-4" />
              Send
            </Button>
          )}
        </form>
      </CardFooter>
        </>
      )}
    </Card>
    </div>
  );
}
