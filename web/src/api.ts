/** Typed REST & SSE client for the UlakRSS /api/v1 backend. */

import { SSEParser } from "./sse";

export interface User {
  id: string;
  email: string | null;
  display_name: string | null;
  role: string;
  last_login_at: string | null;
  created_at: string;
  ai_managed_by_admin: boolean;
  ai_group_id: string | null;
  ai_group_name: string | null;
  effective_ai_label: string | null;
  effective_tagging_method: string;
}

export interface AdminUser {
  id: string;
  oidc_issuer: string;
  email: string | null;
  display_name: string | null;
  role: string;
  has_logged_in: boolean;
  last_login_at: string | null;
  created_at: string;
  ai_managed_by_admin: boolean;
  ai_group_id: string | null;
  ai_group_name: string | null;
}

export interface AdminUserList {
  users: AdminUser[];
  delegated_admin_id: string | null;
  max_delegated_admins: number;
}

export interface JobQueueSummary {
  pending: number;
  generating: number;
  completed: number;
  failed: number;
}

export interface FeedHealthItem {
  id: string;
  url: string;
  title: string | null;
  subscriber_count: number;
  entry_count: number;
  failure_count: number;
  last_fetched_at: string | null;
  next_fetch_at: string;
  is_due: boolean;
}

export interface AdminDiagnostics {
  database_dialect: string;
  total_users: number;
  total_feeds: number;
  total_entries: number;
  failing_feeds_count: number;
  due_feeds_count: number;
  snapshots: JobQueueSummary;
  archives: JobQueueSummary;
  feeds: FeedHealthItem[];
}

export interface Feed {
  id: string;
  url: string;
  title: string | null;
  site_url: string | null;
  last_fetched_at: string | null;
  failure_count: number;
}

export interface Subscription {
  id: string;
  feed_id: string;
  custom_title: string | null;
  category: string | null;
  auto_archive_enabled: boolean;
  created_at: string;
  feed: Feed;
}

export interface DiscoveredFeed {
  url: string;
  title: string | null;
  content_type: string | null;
}

export interface FeedRefreshResult {
  feed_id: string;
  status: string;
  new_entries: number;
  http_status: number | null;
  error: string | null;
}

export interface EntryStats {
  total_unread: number;
  total_starred: number;
  unread_by_feed: Record<string, number>;
  unread_by_category: Record<string, number>;
}

export interface Entry {
  id: string;
  feed_id: string;
  feed_title: string | null;
  guid: string;
  title: string;
  url: string | null;
  author: string | null;
  content_html: string;
  content_text: string;
  tags: string[];
  published_at: string;
  created_at: string;
  is_read: boolean;
  is_starred: boolean;
}

export interface TagCount {
  tag: string;
  count: number;
}

export interface CursorPage<T> {
  items: T[];
  next_cursor: string | null;
  has_more: boolean;
  total_count?: number | null;
}

export interface DigestCitation {
  entry_id: string;
  title: string;
  url: string | null;
}

export interface DigestSection {
  heading: string;
  summary: string;
  citation_entry_ids: string[];
}

export interface DashboardDigest {
  headline: string;
  sections: DigestSection[];
  key_takeaways: string[];
  citations: DigestCitation[];
  error?: string;
}

export interface Dashboard {
  id: string;
  title: string;
  prompt: string;
  feed_ids: string[] | null;
  categories: string[] | null;
  tags: string[] | null;
  source_dashboard_ids: string[] | null;
  position: number;
  is_default_landing: boolean;
  timeframe_days: number;
  auto_schedule_enabled: boolean;
  schedule_cron: string | null;
  max_archived_snapshots: number | null;
}

export interface DashboardSnapshot {
  id: string;
  dashboard_id: string;
  period_start: string;
  period_end: string;
  trigger_type: string;
  status: string;
  content_json: DashboardDigest | null;
  model_used: string | null;
  token_usage: { prompt_tokens?: number; completion_tokens?: number; total_tokens?: number } | null;
  created_at: string;
}

export interface AIConfig {
  id: string;
  name: string | null;
  provider: string;
  model_name: string;
  base_url: string | null;
  has_api_key: boolean;
  is_default: boolean;
}

export interface AIProviderOption {
  value: string;
  label: string;
  baseUrlPlaceholder: string;
}

export const AI_PROVIDER_OPTIONS: AIProviderOption[] = [
  {
    value: "openai",
    label: "OpenAI / OpenAI-Compatible (LiteLLM, vLLM)",
    baseUrlPlaceholder: "https://api.openai.com/v1 or https://your-proxy (/v1 auto-added)",
  },
  {
    value: "anthropic",
    label: "Anthropic (Claude)",
    baseUrlPlaceholder: "Optional (uses Anthropic default)",
  },
  {
    value: "gemini",
    label: "Google Gemini",
    baseUrlPlaceholder: "Optional (uses Gemini default)",
  },
  {
    value: "ollama",
    label: "Ollama (Local)",
    baseUrlPlaceholder: "http://ollama:11434",
  },
  {
    value: "openrouter",
    label: "OpenRouter",
    baseUrlPlaceholder: "https://openrouter.ai/api/v1",
  },
  {
    value: "groq",
    label: "Groq",
    baseUrlPlaceholder: "https://api.groq.com/openai/v1",
  },
  {
    value: "mistral",
    label: "Mistral AI",
    baseUrlPlaceholder: "Optional (uses Mistral default)",
  },
  {
    value: "deepseek",
    label: "DeepSeek",
    baseUrlPlaceholder: "https://api.deepseek.com/v1",
  },
  {
    value: "xai",
    label: "xAI (Grok)",
    baseUrlPlaceholder: "https://api.x.ai/v1",
  },
  {
    value: "azure",
    label: "Azure OpenAI",
    baseUrlPlaceholder: "https://<resource>.openai.azure.com",
  },
  {
    value: "bedrock",
    label: "AWS Bedrock",
    baseUrlPlaceholder: "Optional (uses AWS region endpoint)",
  },
  {
    value: "openai_compatible",
    label: "Custom OpenAI-Compatible",
    baseUrlPlaceholder: "https://your-endpoint.example.com (/v1 auto-added)",
  },
];

export interface AIConfigTestResult {
  ok: boolean;
  model: string;
  latency_ms: number;
  error: string | null;
}

export interface UserTaggingSettings {
  managed_by_admin: boolean;
  tagging_method: "default" | "yake" | "ai" | "both";
  tagging_ai_config_id: string | null;
  tagging_model_override: string | null;
  tagging_max_tags: number;
  effective_method: string;
}

export interface GlobalAIConfig {
  id: string;
  name: string;
  provider: string;
  model_name: string;
  base_url: string | null;
  has_api_key: boolean;
  is_default: boolean;
  created_at: string;
  updated_at: string;
}

export interface SystemAISettings {
  default_global_ai_config_id: string | null;
  tagging_method: "yake" | "ai" | "both";
  tagging_ai_config_id: string | null;
  tagging_model_override: string | null;
  tagging_max_tags: number;
  updated_at: string;
}

export interface AIGroup {
  id: string;
  name: string;
  description: string | null;
  ai_config_id: string | null;
  tagging_method: "inherit" | "yake" | "ai" | "both";
  tagging_ai_config_id: string | null;
  tagging_model_override: string | null;
  member_count: number;
  created_at: string;
  updated_at: string;
}

export interface APIToken {
  id: string;
  name: string;
  scopes: string[];
  last_used_at: string | null;
  expires_at: string | null;
  created_at: string;
  token?: string;
}

export type QueueItemKind = "dashboard_digest" | "pdf_archive" | "retag_batch";
export type QueueItemStatus = "pending" | "generating" | "completed" | "failed" | "cancelled";

export interface QueueItem {
  id: string;
  kind: QueueItemKind;
  title: string;
  subtitle: string | null;
  status: QueueItemStatus;
  target_id: string;
  model_used: string | null;
  error: string | null;
  created_at: string;
  cancellable: boolean;
}

export interface QueueListResponse {
  active_count: number;
  items: QueueItem[];
}

export interface EntryRetagResponse {
  entry_id: string;
  tags: string[];
  method_used: string;
}

export interface RetagJob {
  id: string;
  status: QueueItemStatus;
  method_label: string;
  batch_size: number;
  total_entries: number;
  processed_entries: number;
  failed_entries: number;
  error: string | null;
  created_at: string;
  updated_at: string;
}

export interface ArchivedChatSource {
  entry_id: string;
  title: string;
  url: string | null;
}

export interface ArchivedChatMessage {
  role: "user" | "assistant";
  content: string;
  sources?: ArchivedChatSource[];
  model_used?: string | null;
}

export interface ArchivedChatSummary {
  id: string;
  title: string;
  message_count: number;
  timeframe_days: number | null;
  scoped_feed_ids: string[] | null;
  scoped_tags: string[] | null;
  created_at: string;
}

export interface ArchivedChat extends ArchivedChatSummary {
  messages: ArchivedChatMessage[];
}

export interface NicheShare {
  id: string;
  niche_id: string;
  shared_with_user_id: string;
  shared_with_email: string | null;
  shared_with_display_name: string | null;
  status: "pending" | "accepted" | "declined";
  created_at: string;
  responded_at: string | null;
}

export interface NicheInvite {
  share_id: string;
  niche_id: string;
  niche_name: string;
  niche_description: string | null;
  owner_id: string;
  owner_email: string | null;
  owner_display_name: string | null;
  feed_count: number;
  status: "pending" | "accepted" | "declined";
  created_at: string;
  responded_at: string | null;
}

export interface Niche {
  id: string;
  owner_id: string;
  owner_email: string | null;
  owner_display_name: string | null;
  is_owner: boolean;
  share_id: string | null;
  name: string;
  description: string | null;
  feed_ids: string[] | null;
  categories: string[] | null;
  tags: string[] | null;
  resolved_feeds: Feed[];
  shares: NicheShare[];
  created_at: string;
  updated_at: string;
}

export interface NicheListResponse {
  owned: Niche[];
  shared_with_me: Niche[];
  pending_invites: NicheInvite[];
}

export interface NicheCreatePayload {
  name: string;
  description?: string | null;
  feed_ids?: string[] | null;
  categories?: string[] | null;
  tags?: string[] | null;
}

export interface NicheUpdatePayload {
  name?: string;
  description?: string | null;
  feed_ids?: string[] | null;
  categories?: string[] | null;
  tags?: string[] | null;
}

declare global {
  interface Window {
    __ULAKRSS_CONFIG__?: {
      apiBaseUrl?: string;
    };
  }
}

export function getApiBaseUrl(): string {
  if (typeof window === "undefined") return "";
  return (window.__ULAKRSS_CONFIG__?.apiBaseUrl ?? "").trim().replace(/\/+$/, "");
}

export function resolveApiUrl(path: string): string {
  if (/^https?:\/\//i.test(path)) return path;
  const base = getApiBaseUrl();
  if (!base) return path;
  return `${base}${path.startsWith("/") ? path : `/${path}`}`;
}

export class UlakClient {
  private bearerToken: string | null = null;

  setBearerToken(token: string | null): void {
    this.bearerToken = token?.trim() || null;
  }

  private headers(extra: Record<string, string> = {}): Record<string, string> {
    const hdrs: Record<string, string> = { ...extra };
    if (this.bearerToken) {
      hdrs.Authorization = `Bearer ${this.bearerToken}`;
    }
    return hdrs;
  }

  private async request<T>(path: string, init: RequestInit = {}): Promise<T> {
    const response = await fetch(resolveApiUrl(path), {
      ...init,
      credentials: "include",
      headers: this.headers(
        init.body
          ? {
              "Content-Type": "application/json",
              ...(init.headers as Record<string, string> | undefined),
            }
          : (init.headers as Record<string, string> | undefined),
      ),
    });

    if (!response.ok) {
      let detail = `HTTP ${response.status}`;
      try {
        const err = (await response.json()) as { detail?: string };
        if (err.detail) detail = err.detail;
      } catch {
        // ignore JSON parse failure
      }
      throw new Error(detail);
    }

    if (response.status === 204) {
      return undefined as T;
    }
    return (await response.json()) as T;
  }

  async downloadBlob(path: string): Promise<Blob> {
    const response = await fetch(resolveApiUrl(path), {
      credentials: "include",
      headers: this.headers(),
    });
    if (!response.ok) {
      let detail = `HTTP ${response.status}`;
      try {
        const err = (await response.json()) as { detail?: string };
        if (err.detail) detail = err.detail;
      } catch {
        // ignore
      }
      throw new Error(detail);
    }
    return response.blob();
  }

  getMe(): Promise<User> {
    return this.request<User>("/api/v1/auth/me");
  }

  logout(): Promise<void> {
    return this.request<void>("/api/v1/auth/logout", { method: "POST" });
  }

  adminLogin(username: string, password: string): Promise<User> {
    return this.request<User>("/api/v1/admin/auth/login", {
      method: "POST",
      body: JSON.stringify({ username, password }),
    });
  }

  listAdminUsers(): Promise<AdminUserList> {
    return this.request<AdminUserList>("/api/v1/admin/users");
  }

  delegateAdmin(userId: string): Promise<AdminUser> {
    return this.request<AdminUser>(`/api/v1/admin/users/${userId}/delegate-admin`, {
      method: "POST",
    });
  }

  revokeDelegatedAdmin(userId: string): Promise<AdminUser> {
    return this.request<AdminUser>(`/api/v1/admin/users/${userId}/delegate-admin`, {
      method: "DELETE",
    });
  }

  getAdminDiagnostics(): Promise<AdminDiagnostics> {
    return this.request<AdminDiagnostics>("/api/v1/admin/diagnostics");
  }

  resetFeedBackoff(feedId: string): Promise<FeedHealthItem> {
    return this.request<FeedHealthItem>(`/api/v1/admin/feeds/${feedId}/reset-backoff`, {
      method: "POST",
    });
  }

  listGlobalAIConfigs(): Promise<GlobalAIConfig[]> {
    return this.request<GlobalAIConfig[]>("/api/v1/admin/ai-configs");
  }

  createGlobalAIConfig(payload: {
    name: string;
    provider: string;
    model_name: string;
    base_url?: string | null;
    api_key?: string | null;
    is_default?: boolean;
  }): Promise<GlobalAIConfig> {
    return this.request<GlobalAIConfig>("/api/v1/admin/ai-configs", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  updateGlobalAIConfig(
    id: string,
    payload: {
      name?: string;
      provider?: string;
      model_name?: string;
      base_url?: string | null;
      api_key?: string | null;
      is_default?: boolean;
    },
  ): Promise<GlobalAIConfig> {
    return this.request<GlobalAIConfig>(`/api/v1/admin/ai-configs/${id}`, {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  deleteGlobalAIConfig(id: string): Promise<void> {
    return this.request<void>(`/api/v1/admin/ai-configs/${id}`, { method: "DELETE" });
  }

  testGlobalAIConfig(id: string): Promise<AIConfigTestResult> {
    return this.request<AIConfigTestResult>(`/api/v1/admin/ai-configs/${id}/test`, {
      method: "POST",
    });
  }

  getAdminAISettings(): Promise<SystemAISettings> {
    return this.request<SystemAISettings>("/api/v1/admin/ai-settings");
  }

  updateAdminAISettings(payload: {
    default_global_ai_config_id?: string | null;
    tagging_method?: "yake" | "ai" | "both";
    tagging_ai_config_id?: string | null;
    tagging_model_override?: string | null;
    tagging_max_tags?: number;
  }): Promise<SystemAISettings> {
    return this.request<SystemAISettings>("/api/v1/admin/ai-settings", {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  retagGlobalEntries(payload: {
    limit?: number;
    only_untagged?: boolean;
  } = {}): Promise<{ tagged_count: number }> {
    return this.request<{ tagged_count: number }>("/api/v1/admin/tagging/retag", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  listAIGroups(): Promise<AIGroup[]> {
    return this.request<AIGroup[]>("/api/v1/admin/ai-groups");
  }

  createAIGroup(payload: {
    name: string;
    description?: string | null;
    ai_config_id?: string | null;
    tagging_method?: "inherit" | "yake" | "ai" | "both";
    tagging_ai_config_id?: string | null;
    tagging_model_override?: string | null;
  }): Promise<AIGroup> {
    return this.request<AIGroup>("/api/v1/admin/ai-groups", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  updateAIGroup(
    id: string,
    payload: {
      name?: string;
      description?: string | null;
      ai_config_id?: string | null;
      tagging_method?: "inherit" | "yake" | "ai" | "both";
      tagging_ai_config_id?: string | null;
      tagging_model_override?: string | null;
    },
  ): Promise<AIGroup> {
    return this.request<AIGroup>(`/api/v1/admin/ai-groups/${id}`, {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  deleteAIGroup(id: string): Promise<void> {
    return this.request<void>(`/api/v1/admin/ai-groups/${id}`, { method: "DELETE" });
  }

  updateUserAIManagement(
    userId: string,
    payload: {
      ai_managed_by_admin?: boolean;
      ai_group_id?: string | null;
    },
  ): Promise<AdminUser> {
    return this.request<AdminUser>(`/api/v1/admin/users/${userId}/ai-management`, {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  listSubscriptions(): Promise<Subscription[]> {
    return this.request<Subscription[]>("/api/v1/subscriptions");
  }

  createSubscription(payload: {
    url: string;
    custom_title?: string | null;
    category?: string | null;
    auto_archive_enabled?: boolean;
  }): Promise<Subscription> {
    return this.request<Subscription>("/api/v1/subscriptions", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  updateSubscription(
    id: string,
    payload: {
      custom_title?: string | null;
      category?: string | null;
      auto_archive_enabled?: boolean;
    },
  ): Promise<Subscription> {
    return this.request<Subscription>(`/api/v1/subscriptions/${id}`, {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  deleteSubscription(id: string): Promise<void> {
    return this.request<void>(`/api/v1/subscriptions/${id}`, { method: "DELETE" });
  }

  refreshSubscription(id: string): Promise<FeedRefreshResult> {
    return this.request<FeedRefreshResult>(`/api/v1/subscriptions/${id}/refresh`, {
      method: "POST",
    });
  }

  getEntryStats(): Promise<EntryStats> {
    return this.request<EntryStats>("/api/v1/entries/stats");
  }

  discoverFeeds(url: string): Promise<DiscoveredFeed[]> {
    return this.request<DiscoveredFeed[]>("/api/v1/subscriptions/discover", {
      method: "POST",
      body: JSON.stringify({ url }),
    });
  }

  importOpml(
    opmlXml: string,
  ): Promise<{ imported: number; skipped_existing: number; rejected_ssrf: number; errors: string[] }> {
    return this.request("/api/v1/subscriptions/import/opml", {
      method: "POST",
      body: JSON.stringify({ opml_xml: opmlXml }),
    });
  }

  listEntries(params: {
    limit?: number;
    cursor?: string;
    page?: number;
    feed_id?: string;
    niche_id?: string;
    category?: string;
    tag?: string;
    tags?: string[];
    q?: string;
    unread_only?: boolean;
    starred_only?: boolean;
  }): Promise<CursorPage<Entry>> {
    const query = new URLSearchParams();
    if (params.limit) query.set("limit", String(params.limit));
    if (params.cursor) query.set("cursor", params.cursor);
    if (params.page) query.set("page", String(params.page));
    if (params.feed_id) query.set("feed_id", params.feed_id);
    if (params.niche_id) query.set("niche_id", params.niche_id);
    if (params.category) query.set("category", params.category);
    if (params.tag) query.set("tag", params.tag);
    if (params.tags) {
      for (const t of params.tags) {
        if (t.trim()) query.append("tags", t.trim());
      }
    }
    if (params.q) query.set("q", params.q);
    if (params.unread_only) query.set("unread_only", "true");
    if (params.starred_only) query.set("starred_only", "true");
    return this.request<CursorPage<Entry>>(`/api/v1/entries?${query.toString()}`);
  }

  listEntryTags(limit = 50): Promise<TagCount[]> {
    return this.request<TagCount[]>(`/api/v1/entries/tags?limit=${limit}`);
  }

  updateEntryState(
    entryId: string,
    state: { is_read?: boolean; is_starred?: boolean },
  ): Promise<void> {
    return this.request<void>(`/api/v1/entries/${entryId}/state`, {
      method: "PATCH",
      body: JSON.stringify(state),
    });
  }

  bulkMarkRead(payload: { feed_id?: string; niche_id?: string; category?: string } = {}): Promise<{
    updated_count: number;
  }> {
    return this.request("/api/v1/entries/mark-read", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  triggerArchive(entryId: string): Promise<{ status: string }> {
    return this.request(`/api/v1/entries/${entryId}/archive`, { method: "POST" });
  }

  listDashboards(): Promise<Dashboard[]> {
    return this.request<Dashboard[]>("/api/v1/dashboards");
  }

  createDashboard(payload: {
    title: string;
    prompt: string;
    feed_ids?: string[] | null;
    categories?: string[] | null;
    tags?: string[] | null;
    source_dashboard_ids?: string[] | null;
    is_default_landing?: boolean;
    timeframe_days: number;
    auto_schedule_enabled?: boolean;
    schedule_cron?: string | null;
    max_archived_snapshots?: number | null;
  }): Promise<Dashboard> {
    return this.request<Dashboard>("/api/v1/dashboards", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  updateDashboard(
    id: string,
    payload: {
      title?: string;
      prompt?: string;
      feed_ids?: string[] | null;
      categories?: string[] | null;
      tags?: string[] | null;
      source_dashboard_ids?: string[] | null;
      is_default_landing?: boolean;
      timeframe_days?: number;
      auto_schedule_enabled?: boolean;
      schedule_cron?: string | null;
      max_archived_snapshots?: number | null;
    },
  ): Promise<Dashboard> {
    return this.request<Dashboard>(`/api/v1/dashboards/${id}`, {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  reorderDashboards(dashboardIds: string[]): Promise<Dashboard[]> {
    return this.request<Dashboard[]>("/api/v1/dashboards/reorder", {
      method: "PUT",
      body: JSON.stringify({ dashboard_ids: dashboardIds }),
    });
  }

  deleteDashboard(id: string): Promise<void> {
    return this.request<void>(`/api/v1/dashboards/${id}`, { method: "DELETE" });
  }

  refreshDashboard(dashboardId: string): Promise<{ snapshot_id: string; stream_url: string }> {
    return this.request(`/api/v1/dashboards/${dashboardId}/refresh`, { method: "POST" });
  }

  listSnapshots(dashboardId: string): Promise<CursorPage<DashboardSnapshot>> {
    return this.request(`/api/v1/dashboards/${dashboardId}/snapshots?limit=25`);
  }

  deleteSnapshot(snapshotId: string): Promise<void> {
    return this.request<void>(`/api/v1/snapshots/${snapshotId}`, { method: "DELETE" });
  }

  cancelSnapshot(snapshotId: string): Promise<DashboardSnapshot> {
    return this.request<DashboardSnapshot>(`/api/v1/snapshots/${snapshotId}/cancel`, {
      method: "POST",
    });
  }

  listQueue(statusFilter: "active" | "all" = "all", limit = 50): Promise<QueueListResponse> {
    const query = new URLSearchParams({ status_filter: statusFilter, limit: String(limit) });
    return this.request<QueueListResponse>(`/api/v1/queue?${query.toString()}`);
  }

  cancelQueueItem(kind: QueueItemKind, itemId: string): Promise<QueueItem> {
    return this.request<QueueItem>(`/api/v1/queue/${kind}/${itemId}/cancel`, {
      method: "POST",
    });
  }

  listArchivedChats(limit = 50): Promise<ArchivedChatSummary[]> {
    return this.request<ArchivedChatSummary[]>(`/api/v1/chat/archives?limit=${limit}`);
  }

  getArchivedChat(archiveId: string): Promise<ArchivedChat> {
    return this.request<ArchivedChat>(`/api/v1/chat/archives/${archiveId}`);
  }

  archiveChat(payload: {
    title?: string | null;
    messages: ArchivedChatMessage[];
    timeframe_days?: number | null;
    scoped_feed_ids?: string[] | null;
    scoped_tags?: string[] | null;
  }): Promise<ArchivedChat> {
    return this.request<ArchivedChat>("/api/v1/chat/archives", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  deleteArchivedChat(archiveId: string): Promise<void> {
    return this.request<void>(`/api/v1/chat/archives/${archiveId}`, {
      method: "DELETE",
    });
  }

  listAIConfigs(): Promise<AIConfig[]> {
    return this.request<AIConfig[]>("/api/v1/ai-configs");
  }

  createAIConfig(payload: {
    name?: string | null;
    provider: string;
    model_name: string;
    base_url?: string | null;
    api_key?: string | null;
    is_default?: boolean;
  }): Promise<AIConfig> {
    return this.request<AIConfig>("/api/v1/ai-configs", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  updateAIConfig(
    id: string,
    payload: {
      name?: string | null;
      provider?: string;
      model_name?: string;
      base_url?: string | null;
      api_key?: string | null;
      is_default?: boolean;
    },
  ): Promise<AIConfig> {
    return this.request<AIConfig>(`/api/v1/ai-configs/${id}`, {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  deleteAIConfig(id: string): Promise<void> {
    return this.request<void>(`/api/v1/ai-configs/${id}`, { method: "DELETE" });
  }

  testAIConfig(id: string): Promise<AIConfigTestResult> {
    return this.request<AIConfigTestResult>(`/api/v1/ai-configs/${id}/test`, {
      method: "POST",
    });
  }

  getUserTaggingSettings(): Promise<UserTaggingSettings> {
    return this.request<UserTaggingSettings>("/api/v1/ai-configs/tagging");
  }

  updateUserTaggingSettings(payload: {
    tagging_method?: "default" | "yake" | "ai" | "both";
    tagging_ai_config_id?: string | null;
    tagging_model_override?: string | null;
    tagging_max_tags?: number;
  }): Promise<UserTaggingSettings> {
    return this.request<UserTaggingSettings>("/api/v1/ai-configs/tagging", {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  retagUserEntries(): Promise<{ tagged_count: number }> {
    return this.request<{ tagged_count: number }>("/api/v1/ai-configs/tagging/retag", {
      method: "POST",
    });
  }

  retagEntry(entryId: string): Promise<EntryRetagResponse> {
    return this.request<EntryRetagResponse>(`/api/v1/entries/${entryId}/retag`, {
      method: "POST",
    });
  }

  queueFullRetag(batchSize = 15): Promise<RetagJob> {
    return this.request<RetagJob>("/api/v1/ai-configs/tagging/retag-all", {
      method: "POST",
      body: JSON.stringify({ batch_size: batchSize }),
    });
  }

  listTokens(): Promise<APIToken[]> {
    return this.request<APIToken[]>("/api/v1/auth/tokens");
  }

  createToken(name: string, scopes: string[]): Promise<APIToken> {
    return this.request<APIToken>("/api/v1/auth/tokens", {
      method: "POST",
      body: JSON.stringify({ name, scopes }),
    });
  }

  deleteToken(id: string): Promise<void> {
    return this.request<void>(`/api/v1/auth/tokens/${id}`, { method: "DELETE" });
  }

  listNiches(): Promise<NicheListResponse> {
    return this.request<NicheListResponse>("/api/v1/niches");
  }

  createNiche(payload: NicheCreatePayload): Promise<Niche> {
    return this.request<Niche>("/api/v1/niches", {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  updateNiche(id: string, payload: NicheUpdatePayload): Promise<Niche> {
    return this.request<Niche>(`/api/v1/niches/${id}`, {
      method: "PATCH",
      body: JSON.stringify(payload),
    });
  }

  deleteNiche(id: string): Promise<void> {
    return this.request<void>(`/api/v1/niches/${id}`, { method: "DELETE" });
  }

  shareNiche(nicheId: string, payload: { email?: string; user_id?: string }): Promise<NicheShare> {
    return this.request<NicheShare>(`/api/v1/niches/${nicheId}/shares`, {
      method: "POST",
      body: JSON.stringify(payload),
    });
  }

  removeNicheShare(nicheId: string, shareId: string): Promise<void> {
    return this.request<void>(`/api/v1/niches/${nicheId}/shares/${shareId}`, {
      method: "DELETE",
    });
  }

  respondNicheInvite(shareId: string, action: "accept" | "decline"): Promise<NicheInvite> {
    return this.request<NicheInvite>(`/api/v1/niches/invites/${shareId}/respond`, {
      method: "POST",
      body: JSON.stringify({ action }),
    });
  }

  async streamSSE(
    path: string,
    init: RequestInit,
    onEvent: (event: string, data: unknown) => void,
  ): Promise<void> {
    const response = await fetch(resolveApiUrl(path), {
      ...init,
      credentials: "include",
      headers: this.headers(
        init.body
          ? {
              "Content-Type": "application/json",
              ...(init.headers as Record<string, string> | undefined),
            }
          : (init.headers as Record<string, string> | undefined),
      ),
    });
    if (!response.ok || !response.body) {
      let detail = `SSE stream failed: HTTP ${response.status}`;
      try {
        const err = (await response.json()) as { detail?: string };
        if (err.detail) detail = err.detail;
      } catch {
        // ignore
      }
      throw new Error(detail);
    }

    const reader = response.body.getReader();
    const decoder = new TextDecoder();
    const parser = new SSEParser();

    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      const chunk = decoder.decode(value, { stream: true });
      for (const evt of parser.push(chunk)) {
        try {
          onEvent(evt.event, JSON.parse(evt.data));
        } catch {
          onEvent(evt.event, evt.data);
        }
      }
    }
    for (const evt of parser.flush()) {
      try {
        onEvent(evt.event, JSON.parse(evt.data));
      } catch {
        onEvent(evt.event, evt.data);
      }
    }
  }
}

export const apiClient = new UlakClient();
