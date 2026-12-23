import {
  BookOpen,
  FileCode2,
  Layers,
  LayoutDashboard,
  ListChecks,
  LogOut,
  MessageSquare,
  Moon,
  Rss,
  Settings,
  ShieldCheck,
  Sun,
} from "lucide-react";
import { useCallback, useEffect, useState } from "react";
import { toast } from "sonner";

import {
  type AIConfig,
  type APIToken,
  apiClient,
  type Dashboard,
  type EntryStats,
  type NicheListResponse,
  type Subscription,
  type User,
} from "@/api";
import { AdminLoginView } from "@/components/AdminLoginView";
import { AdminView } from "@/components/AdminView";
import { BrandLogo } from "@/components/BrandLogo";
import { ChatView } from "@/components/ChatView";
import { DashboardsView } from "@/components/DashboardsView";
import { FeedsView } from "@/components/FeedsView";
import { LoginView } from "@/components/LoginView";
import { NichesView } from "@/components/NichesView";
import { OpmlView } from "@/components/OpmlView";
import { QueueView } from "@/components/QueueView";
import { ReaderView } from "@/components/ReaderView";
import { SettingsView } from "@/components/SettingsView";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Separator } from "@/components/ui/separator";
import {
  Sidebar,
  SidebarContent,
  SidebarFooter,
  SidebarGroup,
  SidebarGroupContent,
  SidebarGroupLabel,
  SidebarHeader,
  SidebarInset,
  SidebarMenu,
  SidebarMenuBadge,
  SidebarMenuButton,
  SidebarMenuItem,
  SidebarProvider,
  SidebarRail,
  SidebarSeparator,
  SidebarTrigger,
} from "@/components/ui/sidebar";
import { Toaster } from "@/components/ui/sonner";

type NavTab =
  | "dashboards"
  | "reader"
  | "niches"
  | "chat"
  | "feeds"
  | "queue"
  | "settings"
  | "admin"
  | "opml";

const TAB_TITLES: Record<NavTab, string> = {
  dashboards: "Smart Dashboards",
  reader: "Reader",
  niches: "Niches",
  chat: "Agent Chat",
  feeds: "Feeds",
  queue: "Queue",
  settings: "Settings",
  admin: "Admin",
  opml: "OPML Import / Export",
};

const ERROR_NOTICE_RE = /\b(fail(ed|ure)?|error|invalid|denied|rejected|cannot|missing|unauthorized)\b/i;

export function App() {
  const [user, setUser] = useState<User | null>(null);
  const [booting, setBooting] = useState(true);
  const [authError, setAuthError] = useState<string | null>(null);
  const [isAdminLoginRoute, setIsAdminLoginRoute] = useState<boolean>(
    () => window.location.pathname === "/admin/login",
  );
  const [activeTab, setActiveTab] = useState<NavTab>("dashboards");
  const [dark, setDark] = useState<boolean>(() => {
    const stored = localStorage.getItem("ulakrss_theme");
    if (stored) return stored === "dark";
    return window.matchMedia("(prefers-color-scheme: dark)").matches;
  });

  const [subscriptions, setSubscriptions] = useState<Subscription[]>([]);
  const [dashboards, setDashboards] = useState<Dashboard[]>([]);
  const [nichesData, setNichesData] = useState<NicheListResponse>({
    owned: [],
    shared_with_me: [],
    pending_invites: [],
  });
  const [readerInitialNicheId, setReaderInitialNicheId] = useState<string>("");
  const [aiConfigs, setAiConfigs] = useState<AIConfig[]>([]);
  const [tokens, setTokens] = useState<APIToken[]>([]);
  const [stats, setStats] = useState<EntryStats>({
    total_unread: 0,
    total_starred: 0,
    unread_by_feed: {},
    unread_by_category: {},
  });
  const [activeQueueCount, setActiveQueueCount] = useState(0);

  useEffect(() => {
    document.documentElement.classList.toggle("dark", dark);
    localStorage.setItem("ulakrss_theme", dark ? "dark" : "light");
  }, [dark]);

  const showNotice = useCallback((msg: string) => {
    if (!msg) return;
    if (ERROR_NOTICE_RE.test(msg)) {
      toast.error(msg);
    } else {
      toast.success(msg);
    }
  }, []);

  const refreshStats = useCallback(async () => {
    try {
      const next = await apiClient.getEntryStats();
      setStats(next);
    } catch {
      // ignore transient stats error
    }
  }, []);

  const loadWorkspace = useCallback(async () => {
    const [me, subs, dashes, configs, pats, entryStats, queuePage, niches] = await Promise.all([
      apiClient.getMe(),
      apiClient.listSubscriptions(),
      apiClient.listDashboards(),
      apiClient.listAIConfigs(),
      apiClient.listTokens(),
      apiClient.getEntryStats(),
      apiClient.listQueue("active", 50).catch(() => ({ active_count: 0, items: [] })),
      apiClient
        .listNiches()
        .catch(() => ({ owned: [], shared_with_me: [], pending_invites: [] })),
    ]);
    setUser(me);
    setSubscriptions(subs);
    setDashboards(dashes);
    setNichesData(niches);
    setAiConfigs(configs);
    setTokens(pats);
    setStats(entryStats);
    setActiveQueueCount(queuePage.active_count);
  }, []);

  useEffect(() => {
    const savedPat = sessionStorage.getItem("ulakrss_pat");
    if (savedPat) apiClient.setBearerToken(savedPat);

    void (async () => {
      try {
        const me = await apiClient.getMe();
        setUser(me);
        await loadWorkspace();
      } catch {
        setUser(null);
      } finally {
        setBooting(false);
      }
    })();
  }, [loadWorkspace]);

  async function handlePatLogin(token: string) {
    apiClient.setBearerToken(token);
    try {
      const me = await apiClient.getMe();
      sessionStorage.setItem("ulakrss_pat", token);
      setAuthError(null);
      setUser(me);
      await loadWorkspace();
    } catch (err) {
      apiClient.setBearerToken(null);
      setAuthError((err as Error).message);
    }
  }

  async function handleAdminLogin(username: string, password: string) {
    try {
      const me = await apiClient.adminLogin(username, password);
      setAuthError(null);
      setUser(me);
      if (window.location.pathname === "/admin/login") {
        window.history.replaceState({}, "", "/");
        setIsAdminLoginRoute(false);
      }
      await loadWorkspace();
    } catch (err) {
      setAuthError((err as Error).message);
    }
  }

  async function handleLogout() {
    try {
      await apiClient.logout();
    } catch {
      // ignore
    }
    sessionStorage.removeItem("ulakrss_pat");
    apiClient.setBearerToken(null);
    setUser(null);
  }

  if (booting) {
    return (
      <div className="flex min-h-screen items-center justify-center text-sm text-muted-foreground">
        Loading UlakRSS...
      </div>
    );
  }

  if (!user) {
    if (isAdminLoginRoute) {
      return (
        <>
          <Toaster theme={dark ? "dark" : "light"} richColors position="bottom-right" />
          <AdminLoginView
            onAdminLogin={handleAdminLogin}
            onBackToRegularLogin={() => {
              window.history.replaceState({}, "", "/");
              setIsAdminLoginRoute(false);
              setAuthError(null);
            }}
            error={authError}
          />
        </>
      );
    }
    return (
      <>
        <Toaster theme={dark ? "dark" : "light"} richColors position="bottom-right" />
        <LoginView onPatLogin={handlePatLogin} error={authError} />
      </>
    );
  }

  const isAdmin = user.role === "main_admin" || user.role === "admin";
  const allNiches = [...nichesData.owned, ...nichesData.shared_with_me];
  const nichesBadgeCount =
    nichesData.pending_invites.length > 0 ? nichesData.pending_invites.length : allNiches.length;

  const workspaceItems: Array<{ id: NavTab; label: string; icon: typeof Rss; count?: number }> = [
    { id: "dashboards", label: "Smart Dashboards", icon: LayoutDashboard, count: dashboards.length },
    { id: "reader", label: "Reader", icon: BookOpen, count: stats.total_unread },
    { id: "niches", label: "Niches", icon: Layers, count: nichesBadgeCount },
    { id: "chat", label: "Agent Chat", icon: MessageSquare },
    { id: "feeds", label: "Feeds", icon: Rss, count: subscriptions.length },
    { id: "queue", label: "Queue", icon: ListChecks, count: activeQueueCount },
  ];

  const systemItems: Array<{ id: NavTab; label: string; icon: typeof Rss }> = [
    { id: "settings", label: "Settings", icon: Settings },
    ...(isAdmin ? [{ id: "admin" as NavTab, label: "Admin", icon: ShieldCheck }] : []),
  ];

  const toolItems: Array<{ id: NavTab; label: string; icon: typeof Rss }> = [
    { id: "opml", label: "OPML Import / Export", icon: FileCode2 },
  ];

  function renderNavGroup(
    label: string,
    items: Array<{ id: NavTab; label: string; icon: typeof Rss; count?: number }>,
  ) {
    return (
      <SidebarGroup>
        <SidebarGroupLabel>{label}</SidebarGroupLabel>
        <SidebarGroupContent>
          <SidebarMenu>
            {items.map((item) => {
              const Icon = item.icon;
              const active = activeTab === item.id;
              return (
                <SidebarMenuItem key={item.id}>
                  <SidebarMenuButton
                    isActive={active}
                    onClick={() => setActiveTab(item.id)}
                    tooltip={
                      item.count !== undefined && item.count > 0
                        ? `${item.label} (${item.count})`
                        : item.label
                    }
                  >
                    <span className="flex min-w-0 items-center gap-2.5 group-data-[collapsible=icon]:gap-0">
                      <Icon className="size-4 shrink-0" />
                      <span className="truncate group-data-[collapsible=icon]:hidden">
                        {item.label}
                      </span>
                    </span>
                    {item.count !== undefined && item.count > 0 && (
                      <SidebarMenuBadge>{item.count}</SidebarMenuBadge>
                    )}
                  </SidebarMenuButton>
                </SidebarMenuItem>
              );
            })}
          </SidebarMenu>
        </SidebarGroupContent>
      </SidebarGroup>
    );
  }

  return (
    <SidebarProvider>
      <Toaster theme={dark ? "dark" : "light"} richColors position="bottom-right" />
      <Sidebar collapsible="icon">
        <SidebarHeader className="h-14 justify-center border-b border-sidebar-border px-4 py-0 group-data-[collapsible=icon]:items-center group-data-[collapsible=icon]:px-0">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2" title="UlakRSS 1.1.0-beta.2">
              <BrandLogo variant="mark" className="size-8 shrink-0" />
              <div className="flex items-center group-data-[collapsible=icon]:hidden">
                <span className="text-sm font-bold tracking-tight">
                  Ulak<span className="text-[#FA5A05]">RSS</span>
                </span>
                <Badge variant="outline" className="ml-2 text-[10px]">
                  1.1.0-beta.2
                </Badge>
              </div>
            </div>
          </div>
        </SidebarHeader>

        <SidebarContent>
          {renderNavGroup("Workspace", workspaceItems)}
          <SidebarSeparator />
          {renderNavGroup("System", systemItems)}
          <SidebarSeparator />
          {renderNavGroup("Tools", toolItems)}
        </SidebarContent>

        <SidebarSeparator />
        <SidebarFooter className="p-3 group-data-[collapsible=icon]:px-2">
          <div className="flex items-center justify-between gap-2 group-data-[collapsible=icon]:justify-center">
            <div className="min-w-0 group-data-[collapsible=icon]:hidden">
              <p className="truncate text-xs font-medium">{user.display_name ?? "User"}</p>
              <p className="truncate text-[11px] text-muted-foreground">{user.email ?? user.role}</p>
            </div>
            <Button
              size="icon"
              variant="ghost"
              onClick={handleLogout}
              aria-label="Logout"
              title={`Logout (${user.display_name ?? user.email ?? "User"})`}
            >
              <LogOut className="size-4" />
            </Button>
          </div>
        </SidebarFooter>
        <SidebarRail />
      </Sidebar>

      <SidebarInset>
        <header className="sticky top-0 z-20 flex h-14 shrink-0 items-center justify-between border-b bg-background/95 px-4 backdrop-blur supports-[backdrop-filter]:bg-background/80">
          <div className="flex min-w-0 items-center gap-2">
            <SidebarTrigger />
            <Separator orientation="vertical" className="h-5" />
            <h1 className="truncate text-sm font-semibold tracking-tight">
              {TAB_TITLES[activeTab]}
            </h1>
          </div>
          <Button
            size="icon"
            variant="ghost"
            onClick={() => setDark((d) => !d)}
            aria-label="Toggle color theme"
          >
            {dark ? <Sun className="size-4" /> : <Moon className="size-4" />}
          </Button>
        </header>

        <main className="min-w-0 flex-1 overflow-x-hidden p-4 md:p-6">
          {activeTab === "dashboards" && (
            <DashboardsView
              dashboards={dashboards}
              subscriptions={subscriptions}
              onReload={loadWorkspace}
              onNotice={showNotice}
            />
          )}
          {activeTab === "reader" && (
            <ReaderView
              subscriptions={subscriptions}
              niches={allNiches}
              initialNicheId={readerInitialNicheId}
              onClearInitialNiche={() => setReaderInitialNicheId("")}
              stats={stats}
              onStatsChange={refreshStats}
              onNotice={showNotice}
            />
          )}
          {activeTab === "niches" && (
            <NichesView
              nichesData={nichesData}
              subscriptions={subscriptions}
              onReload={loadWorkspace}
              onOpenInReader={(nicheId) => {
                setReaderInitialNicheId(nicheId);
                setActiveTab("reader");
              }}
              onNotice={showNotice}
            />
          )}
          {activeTab === "chat" && (
            <ChatView
              currentUser={user}
              subscriptions={subscriptions}
              aiConfigs={aiConfigs}
              onNotice={showNotice}
            />
          )}
          {activeTab === "feeds" && (
            <FeedsView
              subscriptions={subscriptions}
              sharedNiches={nichesData.shared_with_me}
              unreadByFeed={stats.unread_by_feed}
              onReload={loadWorkspace}
              onNotice={showNotice}
            />
          )}
          {activeTab === "queue" && (
            <QueueView onQueueCountChange={setActiveQueueCount} onNotice={showNotice} />
          )}
          {activeTab === "settings" && (
            <SettingsView
              currentUser={user}
              aiConfigs={aiConfigs}
              tokens={tokens}
              onReload={loadWorkspace}
              onNotice={showNotice}
            />
          )}
          {activeTab === "admin" && isAdmin && (
            <AdminView currentUser={user} onUserRefresh={loadWorkspace} onNotice={showNotice} />
          )}
          {activeTab === "opml" && (
            <OpmlView
              subscriptionCount={subscriptions.length}
              onReload={loadWorkspace}
              onNotice={showNotice}
            />
          )}
        </main>
      </SidebarInset>
    </SidebarProvider>
  );
}
