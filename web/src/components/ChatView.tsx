import {
  Archive,
  ArrowLeft,
  Bot,
  Check,
  ChevronsUpDown,
  Copy,
  Filter,
  Loader2,
  Lock,
  Sparkles,
  Star,
  Trash2,
  User as UserIcon,
  X,
} from "lucide-react";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";

import {
  type AIConfig,
  apiClient,
  type ArchivedChat,
  type ArchivedChatSummary,
  type Subscription,
  type TagCount,
  type User,
} from "@/api";
import { ChatMarkdown } from "@/components/ai-elements/chat-markdown";
import {
  Conversation,
  ConversationContent,
  ConversationEmptyState,
  ConversationScrollButton,
} from "@/components/ai-elements/conversation";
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
} from "@/components/ai-elements/inline-citation";
import {
  Message,
  MessageAction,
  MessageActions,
  MessageAvatar,
  MessageContent,
} from "@/components/ai-elements/message";
import {
  ModelSelector,
  ModelSelectorContent,
  ModelSelectorEmpty,
  ModelSelectorGroup,
  ModelSelectorInput,
  ModelSelectorItem,
  ModelSelectorList,
  ModelSelectorName,
  ModelSelectorTrigger,
} from "@/components/ai-elements/model-selector";
import {
  PromptInput,
  PromptInputFooter,
  PromptInputSubmit,
  PromptInputTextarea,
  PromptInputTools,
} from "@/components/ai-elements/prompt-input";
import { FeedCombobox } from "@/components/FeedCombobox";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Drawer,
  DrawerClose,
  DrawerContent,
  DrawerDescription,
  DrawerHeader,
  DrawerTitle,
} from "@/components/ui/drawer";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { ScrollArea } from "@/components/ui/scroll-area";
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

function agentLabel(cfg: AIConfig): string {
  return cfg.name ? cfg.name : `${cfg.provider} / ${cfg.model_name}`;
}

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
  const [modelSelectorOpen, setModelSelectorOpen] = useState(false);
  const [scopeOpen, setScopeOpen] = useState(false);
  const [subscriptions, setSubscriptions] = useState<Subscription[]>(initialSubs ?? []);
  const [aiConfigs, setAiConfigs] = useState<AIConfig[]>(initialConfigs ?? []);
  const [archivesOpen, setArchivesOpen] = useState(false);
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

  const defaultConfig = useMemo(
    () => aiConfigs.find((cfg) => cfg.is_default) ?? aiConfigs[0] ?? null,
    [aiConfigs],
  );
  const activeConfig = useMemo(
    () => aiConfigs.find((cfg) => cfg.id === selectedAiConfigId) ?? defaultConfig,
    [aiConfigs, selectedAiConfigId, defaultConfig],
  );

  const groupedConfigs = useMemo(() => {
    const groups = new Map<string, AIConfig[]>();
    for (const cfg of aiConfigs) {
      const key = cfg.provider.toUpperCase();
      const existing = groups.get(key);
      if (existing) existing.push(cfg);
      else groups.set(key, [cfg]);
    }
    return Array.from(groups.entries());
  }, [aiConfigs]);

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

  async function handleCopyMessage(content: string) {
    try {
      await navigator.clipboard.writeText(content);
      onNotice("Copied message to clipboard.");
    } catch {
      onNotice("Failed to copy message.");
    }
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

  function renderCitationsPill(sources?: ChatSource[]) {
    if (!sources || sources.length === 0) return null;
    return (
      <InlineCitation>
        <InlineCitationCard>
          <InlineCitationCardTrigger sources={sources.map((s) => s.url)} />
          <InlineCitationCardBody>
            <InlineCitationCarousel>
              {sources.length > 1 && (
                <InlineCitationCarouselHeader>
                  <InlineCitationCarouselIndex />
                  <div className="flex items-center gap-0.5">
                    <InlineCitationCarouselPrev />
                    <InlineCitationCarouselNext />
                  </div>
                </InlineCitationCarouselHeader>
              )}
              <InlineCitationCarouselContent>
                {sources.map((s) => (
                  <InlineCitationCarouselItem key={s.entry_id}>
                    <InlineCitationSource title={s.title} url={s.url} />
                  </InlineCitationCarouselItem>
                ))}
              </InlineCitationCarouselContent>
            </InlineCitationCarousel>
          </InlineCitationCardBody>
        </InlineCitationCard>
      </InlineCitation>
    );
  }

  const activeScopeCount = selectedFeedIds.length + selectedTags.length;

  return (
    <>
      <div className="flex h-[calc(100vh-7.5rem)] flex-col overflow-hidden rounded-xl border bg-card">
        {/* Top bar */}
        <div className="flex flex-wrap items-center justify-between gap-2 border-b px-4 py-3">
          <div className="min-w-0">
            <h2 className="text-sm font-semibold">Interactive News Agent Chat</h2>
            <p className="truncate text-xs text-muted-foreground">
              {selectedFeedIds.length === 0
                ? "All subscribed feeds"
                : `${selectedFeedIds.length} scoped feed(s)`}{" "}
              · Last {timeframeDays}d
              {selectedTags.length > 0 ? ` · ${selectedTags.length} tag(s)` : ""}
            </p>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <Button
              type="button"
              variant="outline"
              size="sm"
              onClick={() => {
                setArchivesOpen(true);
                void loadArchives();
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
                  Archive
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
          </div>
        </div>

        {/* Conversation */}
        <Conversation>
          <ConversationContent className="min-h-full">
            {messages.length === 0 ? (
              <ConversationEmptyState
                icon={<Bot className="size-5" />}
                title="Ask anything about your feeds"
                description={`Retrieves relevant RSS articles across ${
                  selectedFeedIds.length === 0
                    ? "all subscribed feeds"
                    : `${selectedFeedIds.length} selected feed(s)`
                } from the last ${timeframeDays} days with cited answers.`}
              >
                <div className="mt-3 flex max-w-xl flex-wrap justify-center gap-2">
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
              </ConversationEmptyState>
            ) : (
              messages.map((msg, idx) => (
                <Message key={idx} from={msg.role}>
                  <MessageAvatar from={msg.role}>
                    {msg.role === "user" ? (
                      <UserIcon className="size-4" />
                    ) : (
                      <Bot className="size-4" />
                    )}
                  </MessageAvatar>
                  <MessageContent from={msg.role}>
                    {msg.role === "user" ? (
                      <div className="whitespace-pre-wrap">{msg.content}</div>
                    ) : msg.content ? (
                      <ChatMarkdown content={msg.content} />
                    ) : streaming && idx === messages.length - 1 ? (
                      <span className="inline-flex items-center gap-2 text-muted-foreground">
                        <Loader2 className="size-3.5 animate-spin" />
                        Thinking...
                      </span>
                    ) : msg.aborted ? (
                      <div className="text-muted-foreground">(Generation stopped)</div>
                    ) : null}

                    {msg.role === "assistant" && (
                      <MessageActions>
                        {msg.content && (
                          <MessageAction
                            tooltip="Copy message"
                            onClick={() => void handleCopyMessage(msg.content)}
                          >
                            <Copy className="size-3.5" />
                          </MessageAction>
                        )}
                        {renderCitationsPill(msg.sources)}
                        {msg.modelUsed && (
                          <Badge variant="outline" className="text-[10px]">
                            {msg.modelUsed}
                          </Badge>
                        )}
                        {msg.aborted && (
                          <Badge variant="secondary" className="text-[10px]">
                            Stopped
                          </Badge>
                        )}
                      </MessageActions>
                    )}
                  </MessageContent>
                </Message>
              ))
            )}
          </ConversationContent>
          <ConversationScrollButton />
        </Conversation>

        {/* Prompt Input Bar */}
        <div className="border-t bg-muted/20 p-3 md:p-4">
          <div className="mx-auto w-full max-w-4xl">
            <PromptInput onSubmitPrompt={() => void submitPrompt(input)}>
              <PromptInputTextarea
                value={input}
                onChange={(e) => setInput(e.target.value)}
                onSubmitEnter={() => void submitPrompt(input)}
                placeholder="Ask a question about your RSS feeds... (Shift+Enter for newline)"
                disabled={streaming}
              />
              <PromptInputFooter>
                <PromptInputTools>
                  {/* Scope Popover */}
                  <Popover open={scopeOpen} onOpenChange={setScopeOpen}>
                    <PopoverTrigger asChild>
                      <Button
                        type="button"
                        variant={activeScopeCount > 0 ? "secondary" : "outline"}
                        size="sm"
                        className="h-8 gap-1.5 px-2.5 text-xs"
                      >
                        <Filter className="size-3.5" />
                        Scope
                        {activeScopeCount > 0 && (
                          <Badge variant="default" className="px-1.5 py-0 text-[10px]">
                            {activeScopeCount}
                          </Badge>
                        )}
                      </Button>
                    </PopoverTrigger>
                    <PopoverContent align="start" side="top" className="w-[340px] space-y-4 p-4">
                      <div className="flex items-center justify-between">
                        <span className="text-xs font-semibold">Chat Context Scope</span>
                        <Button
                          type="button"
                          variant="ghost"
                          size="icon"
                          className="size-6"
                          onClick={() => setScopeOpen(false)}
                          aria-label="Close scope popover"
                        >
                          <X className="size-3.5" />
                        </Button>
                      </div>

                      <div className="space-y-1.5">
                        <p className="text-[11px] font-medium text-muted-foreground">Timeframe</p>
                        <div className="flex flex-wrap gap-1.5">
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
                      </div>

                      {subscriptions.length > 0 && (
                        <div className="space-y-1.5">
                          <div className="flex items-center justify-between">
                            <p className="text-[11px] font-medium text-muted-foreground">
                              Feeds ({selectedFeedIds.length === 0 ? "All" : selectedFeedIds.length})
                            </p>
                            {selectedFeedIds.length > 0 && (
                              <button
                                type="button"
                                onClick={() => setSelectedFeedIds([])}
                                className="text-[11px] text-primary hover:underline cursor-pointer"
                              >
                                Reset
                              </button>
                            )}
                          </div>
                          <FeedCombobox
                            subscriptions={subscriptions}
                            selectedFeedIds={selectedFeedIds}
                            onChange={setSelectedFeedIds}
                            placeholder="All subscribed feeds..."
                          />
                        </div>
                      )}

                      {availableTags.length > 0 && (
                        <div className="space-y-1.5">
                          <div className="flex items-center justify-between">
                            <p className="text-[11px] font-medium text-muted-foreground">
                              Tags ({selectedTags.length === 0 ? "All" : selectedTags.length})
                            </p>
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
                          <ScrollArea className="max-h-32">
                            <div className="flex flex-wrap gap-1.5 pr-2">
                              {availableTags.map((item) => {
                                const active = selectedTags.includes(item.tag);
                                return (
                                  <button
                                    key={item.tag}
                                    type="button"
                                    onClick={() => toggleTag(item.tag)}
                                    className={cn(
                                      "rounded-md border px-2 py-0.5 text-[11px] transition-colors cursor-pointer",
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
                          </ScrollArea>
                        </div>
                      )}
                    </PopoverContent>
                  </Popover>

                  {/* Model Selector */}
                  {currentUser?.ai_managed_by_admin ? (
                    <Badge variant="secondary" className="h-8 px-2.5 text-xs font-normal">
                      Managed AI: {currentUser.effective_ai_label ?? "Admin Default"}
                    </Badge>
                  ) : (
                    aiConfigs.length > 0 && (
                      <ModelSelector open={modelSelectorOpen} onOpenChange={setModelSelectorOpen}>
                        <ModelSelectorTrigger>
                          <Sparkles className="size-3.5 text-muted-foreground" />
                          <span className="max-w-[180px] truncate">
                            {activeConfig ? agentLabel(activeConfig) : "Select model"}
                          </span>
                          <ChevronsUpDown className="size-3 opacity-60" />
                        </ModelSelectorTrigger>
                        <ModelSelectorContent>
                          <ModelSelectorInput />
                          <ModelSelectorList>
                            <ModelSelectorEmpty>No matching agents.</ModelSelectorEmpty>
                            {groupedConfigs.map(([providerKey, cfgs]) => (
                              <ModelSelectorGroup key={providerKey} heading={providerKey}>
                                {cfgs.map((cfg) => {
                                  const selected = activeConfig?.id === cfg.id;
                                  return (
                                    <ModelSelectorItem
                                      key={cfg.id}
                                      value={cfg.id}
                                      keywords={[
                                        cfg.name ?? "",
                                        cfg.provider,
                                        cfg.model_name,
                                      ]}
                                      onSelect={() => {
                                        setSelectedAiConfigId(cfg.id);
                                        setModelSelectorOpen(false);
                                      }}
                                      className="text-xs"
                                    >
                                      <Check
                                        className={cn(
                                          "size-3.5 shrink-0",
                                          selected ? "opacity-100" : "opacity-0",
                                        )}
                                      />
                                      <ModelSelectorName>
                                        <span className="block truncate font-medium">
                                          {agentLabel(cfg)}
                                        </span>
                                        {cfg.name && (
                                          <span className="block truncate font-mono text-[10px] text-muted-foreground">
                                            {cfg.model_name}
                                          </span>
                                        )}
                                      </ModelSelectorName>
                                      {cfg.is_default && (
                                        <Badge variant="outline" className="gap-0.5 text-[10px]">
                                          <Star className="size-2.5" /> Default
                                        </Badge>
                                      )}
                                    </ModelSelectorItem>
                                  );
                                })}
                              </ModelSelectorGroup>
                            ))}
                          </ModelSelectorList>
                        </ModelSelectorContent>
                      </ModelSelector>
                    )
                  )}
                </PromptInputTools>

                <PromptInputSubmit
                  status={streaming ? "streaming" : "ready"}
                  onStop={handleStop}
                  disabled={!input.trim()}
                />
              </PromptInputFooter>
            </PromptInput>
          </div>
        </div>
      </div>

      {/* Archives Drawer */}
      <Drawer direction="right" open={archivesOpen} onOpenChange={setArchivesOpen}>
        <DrawerContent>
          <DrawerHeader className="border-b">
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                {selectedArchive && (
                  <Button
                    type="button"
                    size="icon"
                    variant="ghost"
                    className="size-7"
                    onClick={() => setSelectedArchive(null)}
                    aria-label="Back to archives list"
                  >
                    <ArrowLeft className="size-4" />
                  </Button>
                )}
                <div>
                  <DrawerTitle className="flex items-center gap-1.5">
                    <Archive className="size-4" />
                    {selectedArchive ? selectedArchive.title : "Archived Chats"}
                  </DrawerTitle>
                  <DrawerDescription>
                    {selectedArchive
                      ? `Read-only snapshot from ${new Date(selectedArchive.created_at).toLocaleString()}`
                      : `${archives.length} saved read-only conversation(s)`}
                  </DrawerDescription>
                </div>
              </div>
              <DrawerClose asChild>
                <Button type="button" size="icon" variant="ghost" className="size-7">
                  <X className="size-4" />
                </Button>
              </DrawerClose>
            </div>
          </DrawerHeader>

          <ScrollArea className="min-h-0 flex-1">
            <div className="space-y-3 p-4">
              {selectedArchive ? (
                <>
                  <div className="flex items-center justify-between gap-2 rounded-lg border bg-muted/30 px-3 py-2 text-xs text-muted-foreground">
                    <span className="flex items-center gap-1.5">
                      <Lock className="size-3.5 shrink-0" />
                      Read-only archive — cannot be resumed.
                    </span>
                    <Button
                      type="button"
                      size="sm"
                      variant="ghost"
                      className="h-7 text-destructive hover:bg-destructive/10 hover:text-destructive"
                      onClick={() => void handleDeleteArchive(selectedArchive.id)}
                    >
                      <Trash2 className="size-3.5" />
                      Delete
                    </Button>
                  </div>
                  <Separator />
                  <div className="space-y-4">
                    {selectedArchive.messages.map((msg, idx) => (
                      <Message key={idx} from={msg.role}>
                        <MessageAvatar from={msg.role}>
                          {msg.role === "user" ? (
                            <UserIcon className="size-3.5" />
                          ) : (
                            <Bot className="size-3.5" />
                          )}
                        </MessageAvatar>
                        <MessageContent from={msg.role}>
                          {msg.role === "user" ? (
                            <div className="whitespace-pre-wrap">{msg.content}</div>
                          ) : (
                            <ChatMarkdown content={msg.content} />
                          )}
                          {msg.role === "assistant" && (
                            <MessageActions>
                              {renderCitationsPill(msg.sources)}
                              {msg.model_used && (
                                <Badge variant="outline" className="text-[10px]">
                                  {msg.model_used}
                                </Badge>
                              )}
                            </MessageActions>
                          )}
                        </MessageContent>
                      </Message>
                    ))}
                  </div>
                </>
              ) : loadingArchives && archives.length === 0 ? (
                <div className="flex items-center justify-center py-12 text-xs text-muted-foreground">
                  <Loader2 className="mr-2 size-4 animate-spin" />
                  Loading archived chats...
                </div>
              ) : archives.length === 0 ? (
                <div className="flex flex-col items-center justify-center py-12 text-center text-muted-foreground">
                  <Archive className="mb-3 size-8" />
                  <p className="text-sm font-medium text-foreground">No archived chats yet</p>
                  <p className="mt-1 max-w-xs text-xs">
                    Click <strong>Archive</strong> during a live session to save a read-only copy
                    here.
                  </p>
                </div>
              ) : (
                archives.map((arch) => (
                  <div
                    key={arch.id}
                    className="group flex items-center justify-between gap-2 rounded-lg border p-3 transition-colors hover:bg-muted/40"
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
                ))
              )}
            </div>
          </ScrollArea>
        </DrawerContent>
      </Drawer>
    </>
  );
}
