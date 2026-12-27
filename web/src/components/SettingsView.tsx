import {
  Check,
  Copy,
  Cpu,
  KeyRound,
  Loader2,
  Lock,
  Pencil,
  PlugZap,
  Plus,
  RefreshCw,
  ShieldCheck,
  Star,
  Tags,
  Trash2,
} from "lucide-react";
import { type FormEvent, useEffect, useState } from "react";

import {
  AI_PROVIDER_OPTIONS,
  apiClient,
  type AIConfig,
  type AIConfigTestResult,
  type APIToken,
  type User,
  type UserTaggingSettings,
} from "@/api";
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

interface SettingsViewProps {
  currentUser: User;
  aiConfigs: AIConfig[];
  tokens: APIToken[];
  onReload: () => Promise<void>;
  onNotice: (msg: string) => void;
}

export function SettingsView({
  currentUser,
  aiConfigs,
  tokens,
  onReload,
  onNotice,
}: SettingsViewProps) {
  const [agentName, setAgentName] = useState("");
  const [provider, setProvider] = useState("openai");
  const [modelName, setModelName] = useState("");
  const [baseUrl, setBaseUrl] = useState("");
  const [apiKey, setApiKey] = useState("");
  const [isDefaultAgent, setIsDefaultAgent] = useState(false);

  const [tokenName, setTokenName] = useState("");
  const [createdToken, setCreatedToken] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);
  const [testingId, setTestingId] = useState<string | null>(null);
  const [testResults, setTestResults] = useState<Record<string, AIConfigTestResult>>({});

  const [editingAI, setEditingAI] = useState<AIConfig | null>(null);
  const [editAgentName, setEditAgentName] = useState("");
  const [editProvider, setEditProvider] = useState("openai");
  const [editModelName, setEditModelName] = useState("");
  const [editBaseUrl, setEditBaseUrl] = useState("");
  const [editApiKey, setEditApiKey] = useState("");
  const [editClearApiKey, setEditClearApiKey] = useState(false);
  const [editIsDefault, setEditIsDefault] = useState(false);
  const [savingEditAI, setSavingEditAI] = useState(false);

  const [taggingSettings, setTaggingSettings] = useState<UserTaggingSettings | null>(null);
  const [tagMethod, setTagMethod] = useState<"default" | "yake" | "ai" | "both">("default");
  const [tagAiConfigId, setTagAiConfigId] = useState("");
  const [tagModelOverride, setTagModelOverride] = useState("");
  const [tagMaxTags, setTagMaxTags] = useState("5");
  const [savingTagging, setSavingTagging] = useState(false);
  const [retagging, setRetagging] = useState(false);
  const [queuingFullRetag, setQueuingFullRetag] = useState(false);

  const isManaged = currentUser.ai_managed_by_admin;

  useEffect(() => {
    if (isManaged) return;
    let active = true;
    void (async () => {
      try {
        const res = await apiClient.getUserTaggingSettings();
        if (!active) return;
        setTaggingSettings(res);
        setTagMethod(res.tagging_method);
        setTagAiConfigId(res.tagging_ai_config_id ?? "");
        setTagModelOverride(res.tagging_model_override ?? "");
        setTagMaxTags(String(res.tagging_max_tags));
      } catch {
        // Ignore transient tagging load errors
      }
    })();
    return () => {
      active = false;
    };
  }, [isManaged]);

  async function handleSaveTagging(e: FormEvent) {
    e.preventDefault();
    setSavingTagging(true);
    try {
      const parsedMax = Math.min(10, Math.max(1, Number.parseInt(tagMaxTags, 10) || 5));
      const usesAi = tagMethod === "ai" || tagMethod === "both";
      const updated = await apiClient.updateUserTaggingSettings({
        tagging_method: tagMethod,
        tagging_ai_config_id: usesAi ? tagAiConfigId || null : null,
        tagging_model_override: usesAi ? tagModelOverride.trim() || null : null,
        tagging_max_tags: parsedMax,
      });
      setTaggingSettings(updated);
      setTagMaxTags(String(updated.tagging_max_tags));
      await onReload();
      onNotice("Saved article auto-tagging preferences.");
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setSavingTagging(false);
    }
  }

  async function handleRetagRecent() {
    setRetagging(true);
    try {
      const res = await apiClient.retagUserEntries();
      onNotice(`Tagged ${res.tagged_count} recent article(s) using your preferences.`);
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setRetagging(false);
    }
  }

  async function handleQueueFullRetag() {
    setQueuingFullRetag(true);
    try {
      const job = await apiClient.queueFullRetag(15);
      await onReload();
      if (job.total_entries === 0) {
        onNotice("No articles available to retag.");
      } else {
        onNotice(
          `Queued full retag for ${job.total_entries} article(s) in batches of ${job.batch_size} (${job.method_label}). Track progress in Queue.`,
        );
      }
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setQueuingFullRetag(false);
    }
  }

  async function handleSaveAI(e: FormEvent) {
    e.preventDefault();
    try {
      await apiClient.createAIConfig({
        name: agentName.trim() || null,
        provider: provider.trim(),
        model_name: modelName.trim(),
        base_url: baseUrl.trim() || null,
        api_key: apiKey.trim() || null,
        is_default: isDefaultAgent,
      });
      setAgentName("");
      setModelName("");
      setBaseUrl("");
      setApiKey("");
      setIsDefaultAgent(false);
      await onReload();
      onNotice("Saved BYOK AI agent configuration (API key encrypted with Fernet).");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleSetDefaultAI(cfg: AIConfig) {
    try {
      await apiClient.updateAIConfig(cfg.id, { is_default: true });
      await onReload();
      onNotice(`Set "${cfg.name ?? `${cfg.provider} / ${cfg.model_name}`}" as default agent.`);
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  function openEditAI(cfg: AIConfig) {
    setEditAgentName(cfg.name ?? "");
    setEditProvider(cfg.provider);
    setEditModelName(cfg.model_name);
    setEditBaseUrl(cfg.base_url ?? "");
    setEditApiKey("");
    setEditClearApiKey(false);
    setEditIsDefault(cfg.is_default);
    setEditingAI(cfg);
  }

  async function handleUpdateAI(e: FormEvent) {
    e.preventDefault();
    if (!editingAI) return;
    setSavingEditAI(true);
    try {
      const trimmedKey = editApiKey.trim();
      const payload: {
        name: string | null;
        provider: string;
        model_name: string;
        base_url: string | null;
        is_default: boolean;
        api_key?: string | null;
      } = {
        name: editAgentName.trim() || null,
        provider: editProvider.trim(),
        model_name: editModelName.trim(),
        base_url: editBaseUrl.trim() || null,
        is_default: editIsDefault,
      };
      if (editClearApiKey) {
        payload.api_key = null;
      } else if (trimmedKey) {
        payload.api_key = trimmedKey;
      }

      await apiClient.updateAIConfig(editingAI.id, payload);
      setTestResults((prev) => {
        const next = { ...prev };
        delete next[editingAI.id];
        return next;
      });
      setEditingAI(null);
      await onReload();
      if (editClearApiKey) {
        onNotice("Updated AI agent and removed its stored API key.");
      } else if (trimmedKey) {
        onNotice("Updated AI agent and rotated its encrypted API key.");
      } else {
        onNotice("Updated AI agent settings (existing API key kept).");
      }
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setSavingEditAI(false);
    }
  }

  async function handleDeleteAI(id: string) {
    try {
      await apiClient.deleteAIConfig(id);
      await onReload();
      onNotice("Deleted AI configuration.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleTestAI(id: string) {
    setTestingId(id);
    try {
      const res = await apiClient.testAIConfig(id);
      setTestResults((prev) => ({ ...prev, [id]: res }));
      onNotice(
        res.ok
          ? `Connected to ${res.model} (${res.latency_ms}ms).`
          : `Connection failed for ${res.model}: ${res.error ?? "unknown error"}`,
      );
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setTestingId(null);
    }
  }

  async function handleCreateToken(e: FormEvent) {
    e.preventDefault();
    try {
      const created = await apiClient.createToken(tokenName.trim(), [
        "feeds:read",
        "feeds:write",
        "ai:read",
        "ai:write",
        "mcp",
      ]);
      setTokenName("");
      setCreatedToken(created.token ?? null);
      setCopied(false);
      await onReload();
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleDeleteToken(id: string) {
    try {
      await apiClient.deleteToken(id);
      await onReload();
      onNotice("Revoked Personal Access Token.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleCopyToken() {
    if (!createdToken) return;
    await navigator.clipboard.writeText(createdToken);
    setCopied(true);
    setTimeout(() => setCopied(false), 2000);
  }

  return (
    <div className="grid gap-6 lg:grid-cols-2">
      <div className="space-y-6">
        {isManaged ? (
          <Card>
            <CardHeader>
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2">
                  <ShieldCheck className="size-4 text-primary" />
                  <CardTitle className="text-base">
                    AI &amp; Tagging Managed by Administrator
                  </CardTitle>
                </div>
                <Badge variant="secondary">Managed by Admin</Badge>
              </div>
              <CardDescription className="text-xs">
                Your AI provider, chat/digest model, and article tagging settings are centrally
                managed by an administrator. Personal BYOK setup is disabled for your account.
              </CardDescription>
            </CardHeader>
            <CardContent className="space-y-3 text-sm">
              <div className="flex items-center justify-between rounded-md border bg-muted/20 px-3 py-2">
                <span className="text-xs text-muted-foreground">Assigned Group</span>
                <Badge variant="outline">
                  {currentUser.ai_group_name ?? "Global Default Policy"}
                </Badge>
              </div>
              <div className="flex items-center justify-between rounded-md border bg-muted/20 px-3 py-2">
                <span className="text-xs text-muted-foreground">Active AI Model</span>
                <span className="font-mono text-xs font-medium">
                  {currentUser.effective_ai_label ?? "Configured by Administrator"}
                </span>
              </div>
              <div className="flex items-center justify-between rounded-md border bg-muted/20 px-3 py-2">
                <span className="text-xs text-muted-foreground">Effective Tagging Method</span>
                <Badge variant="outline">{currentUser.effective_tagging_method}</Badge>
              </div>
              <Button
                type="button"
                size="sm"
                variant="outline"
                disabled={queuingFullRetag}
                onClick={() => void handleQueueFullRetag()}
              >
                {queuingFullRetag ? (
                  <Loader2 className="size-3.5 animate-spin" />
                ) : (
                  <Tags className="size-3.5" />
                )}
                Queue Full Retag (All Articles)
              </Button>
            </CardContent>
          </Card>
        ) : (
          <>
            <Card>
              <CardHeader>
                <div className="flex items-center gap-2">
                  <Cpu className="size-4 text-muted-foreground" />
                  <CardTitle className="text-base">BYOK AI Providers</CardTitle>
                </div>
                <CardDescription className="text-xs">
                  Bring your own OpenAI, Anthropic, Gemini, Ollama, or vLLM key. Keys are encrypted
                  at rest with Fernet.
                </CardDescription>
              </CardHeader>
              <CardContent className="space-y-5">
                <form onSubmit={handleSaveAI} className="space-y-3">
                  <div className="space-y-1.5">
                    <Label htmlFor="ai-name">Agent Name (optional)</Label>
                    <Input
                      id="ai-name"
                      value={agentName}
                      onChange={(e) => setAgentName(e.target.value)}
                      placeholder="e.g. Fast Local Qwen, Deep Analyst"
                    />
                  </div>
                  <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <Label htmlFor="ai-provider">Provider</Label>
                <Combobox
                  id="ai-provider"
                  ariaLabel="Provider"
                  value={provider}
                  onValueChange={setProvider}
                  options={AI_PROVIDER_OPTIONS.map((opt) => ({
                    value: opt.value,
                    label: opt.label,
                  }))}
                  searchPlaceholder="Search providers..."
                />
              </div>
              <div className="space-y-1.5">
                <Label htmlFor="ai-model">Model Name</Label>
                <Input
                  id="ai-model"
                  value={modelName}
                  onChange={(e) => setModelName(e.target.value)}
                  placeholder="gpt-4.1-mini / gemini-2.5-flash"
                  required
                />
              </div>
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="ai-base-url">Base URL (optional, /v1 auto-added for OpenAI-compatible)</Label>
              <Input
                id="ai-base-url"
                type="url"
                value={baseUrl}
                onChange={(e) => setBaseUrl(e.target.value)}
                placeholder={
                  AI_PROVIDER_OPTIONS.find((opt) => opt.value === provider)?.baseUrlPlaceholder ??
                  "https://api.openai.com/v1"
                }
              />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="ai-key">API Key</Label>
              <Input
                id="ai-key"
                type="password"
                value={apiKey}
                onChange={(e) => setApiKey(e.target.value)}
                placeholder="sk-... (optional for local Ollama)"
              />
            </div>
            <div className="flex items-center justify-between rounded-md border bg-muted/20 px-3 py-2">
              <Label htmlFor="ai-default-switch" className="text-xs font-normal cursor-pointer">
                Set as default agent for Smart Dashboards &amp; Chat
              </Label>
              <Switch
                id="ai-default-switch"
                checked={isDefaultAgent}
                onCheckedChange={setIsDefaultAgent}
              />
            </div>
            <Button type="submit" className="w-full">
              <Plus className="size-4" />
              Save AI Agent
            </Button>
          </form>

          <Separator />

          <div className="space-y-2">
            {aiConfigs.length === 0 ? (
              <p className="text-center text-xs text-muted-foreground">No agents configured.</p>
            ) : (
              aiConfigs.map((cfg) => {
                const testRes = testResults[cfg.id];
                return (
                  <div
                    key={cfg.id}
                    className="flex items-center justify-between gap-2 rounded-lg border px-3 py-2.5 text-sm"
                  >
                    <div className="min-w-0 space-y-1">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <p className="font-medium">
                          {cfg.name ? cfg.name : `${cfg.provider} / ${cfg.model_name}`}
                        </p>
                        {cfg.is_default && (
                          <Badge variant="default" className="gap-1 text-[10px]">
                            <Star className="size-2.5" /> Default
                          </Badge>
                        )}
                      </div>
                      <div className="flex flex-wrap items-center gap-2 text-xs text-muted-foreground">
                        {cfg.name && (
                          <span className="font-mono text-[11px]">
                            {cfg.provider} / {cfg.model_name}
                          </span>
                        )}
                        {cfg.has_api_key && (
                          <span className="inline-flex items-center gap-1">
                            <Lock className="size-3" /> Encrypted key
                          </span>
                        )}
                        {cfg.base_url && <span className="truncate">{cfg.base_url}</span>}
                        {testRes && (
                          <Badge variant={testRes.ok ? "secondary" : "destructive"}>
                            {testRes.ok
                              ? `OK · ${testRes.latency_ms}ms`
                              : `Failed: ${testRes.error ?? "error"}`}
                          </Badge>
                        )}
                      </div>
                    </div>
                    <div className="flex shrink-0 items-center gap-1">
                      {!cfg.is_default && (
                        <Button
                          size="sm"
                          variant="ghost"
                          onClick={() => void handleSetDefaultAI(cfg)}
                        >
                          Set Default
                        </Button>
                      )}
                      <Button
                        size="sm"
                        variant="outline"
                        onClick={() => openEditAI(cfg)}
                      >
                        <Pencil className="size-3.5" />
                        Edit
                      </Button>
                      <Button
                        size="sm"
                        variant="outline"
                        disabled={testingId === cfg.id}
                        onClick={() => handleTestAI(cfg.id)}
                      >
                        {testingId === cfg.id ? (
                          <Loader2 className="size-3.5 animate-spin" />
                        ) : (
                          <PlugZap className="size-3.5" />
                        )}
                        Test
                      </Button>
                      <Button
                        size="icon"
                        variant="ghost"
                        onClick={() => handleDeleteAI(cfg.id)}
                        aria-label="Delete AI config"
                      >
                        <Trash2 className="size-4 text-muted-foreground hover:text-destructive" />
                      </Button>
                    </div>
                  </div>
                );
              })
            )}
          </div>
        </CardContent>
      </Card>

      <Dialog
        open={editingAI !== null}
        onOpenChange={(open) => {
          if (!open) setEditingAI(null);
        }}
      >
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Edit AI Agent</DialogTitle>
            <DialogDescription className="text-xs">
              Rename this agent, adjust its provider or model, or rotate its encrypted API key.
            </DialogDescription>
          </DialogHeader>
          <form onSubmit={handleUpdateAI} className="space-y-3">
            <div className="space-y-1.5">
              <Label htmlFor="edit-ai-name">Agent Name / Label (optional)</Label>
              <Input
                id="edit-ai-name"
                value={editAgentName}
                onChange={(e) => setEditAgentName(e.target.value)}
                placeholder="e.g. Fast Local Qwen, Deep Analyst"
              />
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <Label htmlFor="edit-ai-provider">Provider</Label>
                <Combobox
                  id="edit-ai-provider"
                  ariaLabel="Provider"
                  value={editProvider}
                  onValueChange={setEditProvider}
                  options={AI_PROVIDER_OPTIONS.map((opt) => ({
                    value: opt.value,
                    label: opt.label,
                  }))}
                  searchPlaceholder="Search providers..."
                />
              </div>
              <div className="space-y-1.5">
                <Label htmlFor="edit-ai-model">Model Name</Label>
                <Input
                  id="edit-ai-model"
                  value={editModelName}
                  onChange={(e) => setEditModelName(e.target.value)}
                  placeholder="gpt-4.1-mini / gemini-2.5-flash"
                  required
                />
              </div>
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="edit-ai-base-url">Base URL (optional)</Label>
              <Input
                id="edit-ai-base-url"
                type="url"
                value={editBaseUrl}
                onChange={(e) => setEditBaseUrl(e.target.value)}
                placeholder={
                  AI_PROVIDER_OPTIONS.find((opt) => opt.value === editProvider)
                    ?.baseUrlPlaceholder ?? "https://api.openai.com/v1"
                }
              />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="edit-ai-key">API Key</Label>
              <Input
                id="edit-ai-key"
                type="password"
                autoComplete="new-password"
                disabled={editClearApiKey}
                value={editApiKey}
                onChange={(e) => setEditApiKey(e.target.value)}
                placeholder={
                  editingAI?.has_api_key
                    ? "Enter new API key (leave blank to keep current)"
                    : "sk-... (optional for local Ollama)"
                }
              />
            </div>
            {editingAI?.has_api_key && (
              <div className="flex items-center justify-between rounded-md border bg-muted/20 px-3 py-2">
                <Label
                  htmlFor="edit-ai-clear-key"
                  className="text-xs font-normal cursor-pointer"
                >
                  Remove stored API key
                </Label>
                <Switch
                  id="edit-ai-clear-key"
                  checked={editClearApiKey}
                  onCheckedChange={(checked) => {
                    setEditClearApiKey(checked);
                    if (checked) setEditApiKey("");
                  }}
                />
              </div>
            )}
            <div className="flex items-center justify-between rounded-md border bg-muted/20 px-3 py-2">
              <Label
                htmlFor="edit-ai-default-switch"
                className="text-xs font-normal cursor-pointer"
              >
                Set as default agent
              </Label>
              <Switch
                id="edit-ai-default-switch"
                checked={editIsDefault}
                onCheckedChange={setEditIsDefault}
              />
            </div>
            <DialogFooter>
              <Button
                type="button"
                variant="outline"
                onClick={() => setEditingAI(null)}
                disabled={savingEditAI}
              >
                Cancel
              </Button>
              <Button type="submit" disabled={savingEditAI}>
                {savingEditAI && <Loader2 className="size-3.5 animate-spin" />}
                Save Changes
              </Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>

      <Card>
        <CardHeader>
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <Tags className="size-4 text-muted-foreground" />
              <CardTitle className="text-base">Automatic Article Tagging</CardTitle>
            </div>
            <Badge variant="outline">
              Active: {taggingSettings?.effective_method ?? currentUser.effective_tagging_method}
            </Badge>
          </div>
          <CardDescription className="text-xs">
            Automatically extract topic tags on incoming articles with local YAKE keywords or a
            dedicated small/mini AI model from your configured providers.
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <form onSubmit={handleSaveTagging} className="space-y-3">
            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <Label htmlFor="user-tag-method">Tagging Method</Label>
                <Combobox
                  id="user-tag-method"
                  ariaLabel="Tagging Method"
                  searchable={false}
                  value={tagMethod}
                  onValueChange={(v) => setTagMethod(v as "default" | "yake" | "ai" | "both")}
                  options={[
                    { value: "default", label: "Default (Follow Global Policy)" },
                    { value: "yake", label: "YAKE (Local Keyword Extractor)" },
                    { value: "ai", label: "AI Small / Mini Model" },
                    { value: "both", label: "Both (YAKE + AI)" },
                  ]}
                />
              </div>
              <div className="space-y-1.5">
                <Label htmlFor="user-tag-max">Max Tags (1-10)</Label>
                <Input
                  id="user-tag-max"
                  type="number"
                  min={1}
                  max={10}
                  value={tagMaxTags}
                  onChange={(e) => setTagMaxTags(e.target.value)}
                />
              </div>
            </div>

            {(tagMethod === "ai" || tagMethod === "both") && (
              <div className="space-y-3 rounded-md border bg-muted/20 p-3">
                {tagMethod === "both" && (
                  <p className="text-xs text-muted-foreground">
                    Combines up to Max Tags from AI and YAKE (deduplicated).
                  </p>
                )}
                <div className="space-y-1.5">
                  <Label htmlFor="user-tag-provider">Provider for Tagging</Label>
                  <Combobox
                    id="user-tag-provider"
                    ariaLabel="Provider for Tagging"
                    value={tagAiConfigId}
                    onValueChange={setTagAiConfigId}
                    options={[
                      { value: "", label: "Use Default BYOK Agent" },
                      ...aiConfigs.map((cfg) => ({
                        value: cfg.id,
                        label: cfg.name
                          ? `${cfg.name} (${cfg.provider} / ${cfg.model_name})`
                          : `${cfg.provider} / ${cfg.model_name}`,
                      })),
                    ]}
                    searchPlaceholder="Search agents..."
                  />
                  {aiConfigs.length === 0 && (
                    <p className="text-xs text-amber-600 dark:text-amber-400">
                      Add a BYOK AI provider above to enable mini-model tagging (falls back to YAKE
                      until configured).
                    </p>
                  )}
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="user-tag-model-override">
                    Small / Mini Model Override <span className="text-muted-foreground">(optional)</span>
                  </Label>
                  <Input
                    id="user-tag-model-override"
                    value={tagModelOverride}
                    onChange={(e) => setTagModelOverride(e.target.value)}
                    placeholder="e.g. gpt-4o-mini, gemini-2.0-flash-lite, llama3.2:3b"
                  />
                </div>
              </div>
            )}

            <div className="flex flex-wrap gap-2">
              <Button type="submit" size="sm" disabled={savingTagging}>
                {savingTagging && <Loader2 className="size-3.5 animate-spin" />}
                Save Tagging Settings
              </Button>
              <Button
                type="button"
                size="sm"
                variant="outline"
                disabled={retagging}
                onClick={handleRetagRecent}
              >
                {retagging ? (
                  <Loader2 className="size-3.5 animate-spin" />
                ) : (
                  <RefreshCw className="size-3.5" />
                )}
                Retag Recent Articles
              </Button>
              <Button
                type="button"
                size="sm"
                variant="outline"
                disabled={queuingFullRetag}
                onClick={() => void handleQueueFullRetag()}
              >
                {queuingFullRetag ? (
                  <Loader2 className="size-3.5 animate-spin" />
                ) : (
                  <Tags className="size-3.5" />
                )}
                Queue Full Retag (All Articles)
              </Button>
            </div>
          </form>
        </CardContent>
      </Card>
          </>
        )}
      </div>

      <Card>
        <CardHeader>
          <div className="flex items-center gap-2">
            <KeyRound className="size-4 text-muted-foreground" />
            <CardTitle className="text-base">Personal Access Tokens (MCP / CLI)</CardTitle>
          </div>
          <CardDescription className="text-xs">
            Use Bearer tokens to connect MCP clients (<code className="font-mono">/mcp/</code>) or
            automation scripts.
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-5">
          <form onSubmit={handleCreateToken} className="flex gap-2">
            <Input
              value={tokenName}
              onChange={(e) => setTokenName(e.target.value)}
              placeholder="Token name (e.g. Claude Desktop)"
              required
            />
            <Button type="submit">Create</Button>
          </form>

          {createdToken && (
            <div className="space-y-2 rounded-lg border border-primary/30 bg-muted/50 p-3">
              <p className="text-xs font-medium">Copy your new token now (shown once):</p>
              <div className="flex items-center gap-2">
                <code className="flex-1 truncate rounded bg-background px-2.5 py-1.5 font-mono text-xs border">
                  {createdToken}
                </code>
                <Button size="sm" variant="outline" onClick={handleCopyToken}>
                  {copied ? <Check className="size-3.5" /> : <Copy className="size-3.5" />}
                  {copied ? "Copied" : "Copy"}
                </Button>
              </div>
            </div>
          )}

          <Separator />

          <div className="space-y-2">
            {tokens.length === 0 ? (
              <p className="text-center text-xs text-muted-foreground">No API tokens created.</p>
            ) : (
              tokens.map((tok) => (
                <div
                  key={tok.id}
                  className="flex items-center justify-between rounded-lg border px-3 py-2.5 text-sm"
                >
                  <div className="min-w-0 space-y-1">
                    <p className="font-medium">{tok.name}</p>
                    <div className="flex flex-wrap gap-1">
                      {tok.scopes.map((s) => (
                        <Badge key={s} variant="secondary" className="text-[10px]">
                          {s}
                        </Badge>
                      ))}
                    </div>
                  </div>
                  <Button
                    size="icon"
                    variant="ghost"
                    onClick={() => handleDeleteToken(tok.id)}
                    aria-label={`Revoke ${tok.name}`}
                  >
                    <Trash2 className="size-4 text-muted-foreground hover:text-destructive" />
                  </Button>
                </div>
              ))
            )}
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
