import {
  BookOpen,
  Check,
  Edit3,
  Layers,
  Plus,
  Share2,
  Trash2,
  UserPlus,
  Users,
  X,
} from "lucide-react";
import { type FormEvent, useEffect, useState } from "react";

import {
  apiClient,
  type Niche,
  type NicheListResponse,
  type Subscription,
  type TagCount,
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
import { Textarea } from "@/components/ui/textarea";

interface NichesViewProps {
  nichesData: NicheListResponse;
  subscriptions: Subscription[];
  onReload: () => Promise<void>;
  onOpenInReader: (nicheId: string) => void;
  onNotice: (msg: string) => void;
}

export function NichesView({
  nichesData,
  subscriptions,
  onReload,
  onOpenInReader,
  onNotice,
}: NichesViewProps) {
  const [formOpen, setFormOpen] = useState(false);
  const [editingNiche, setEditingNiche] = useState<Niche | null>(null);
  const [name, setName] = useState("");
  const [description, setDescription] = useState("");
  const [selectedFeedIds, setSelectedFeedIds] = useState<string[]>([]);
  const [selectedCategories, setSelectedCategories] = useState<string[]>([]);
  const [selectedTags, setSelectedTags] = useState<string[]>([]);
  const [customTagInput, setCustomTagInput] = useState("");
  const [availableTags, setAvailableTags] = useState<TagCount[]>([]);
  const [saving, setSaving] = useState(false);

  const [shareEmails, setShareEmails] = useState<Record<string, string>>({});
  const [sharingNicheId, setSharingNicheId] = useState<string | null>(null);

  const availableCategories = Array.from(
    new Set(
      subscriptions
        .map((s) => (s.category ?? "").trim())
        .filter((c) => c.length > 0),
    ),
  ).sort((a, b) => a.localeCompare(b));

  useEffect(() => {
    void (async () => {
      try {
        const tags = await apiClient.listEntryTags(80);
        setAvailableTags(tags);
      } catch {
        // non-critical
      }
    })();
  }, []);

  function openCreateDialog() {
    setEditingNiche(null);
    setName("");
    setDescription("");
    setSelectedFeedIds([]);
    setSelectedCategories([]);
    setSelectedTags([]);
    setCustomTagInput("");
    setFormOpen(true);
  }

  function openEditDialog(niche: Niche) {
    setEditingNiche(niche);
    setName(niche.name);
    setDescription(niche.description ?? "");
    setSelectedFeedIds(niche.feed_ids ?? []);
    setSelectedCategories(niche.categories ?? []);
    setSelectedTags(niche.tags ?? []);
    setCustomTagInput("");
    setFormOpen(true);
  }

  function toggleItem(list: string[], value: string, setter: (next: string[]) => void) {
    setter(list.includes(value) ? list.filter((x) => x !== value) : [...list, value]);
  }

  function handleAddCustomTag() {
    const cleaned = customTagInput.trim().replace(/^#+/, "").toLowerCase();
    if (!cleaned) return;
    if (!selectedTags.includes(cleaned)) {
      setSelectedTags([...selectedTags, cleaned]);
    }
    setCustomTagInput("");
  }

  async function handleSaveNiche(e: FormEvent) {
    e.preventDefault();
    if (!name.trim()) return;
    setSaving(true);
    try {
      const payload = {
        name: name.trim(),
        description: description.trim() || null,
        feed_ids: selectedFeedIds,
        categories: selectedCategories,
        tags: selectedTags,
      };
      if (editingNiche) {
        await apiClient.updateNiche(editingNiche.id, payload);
        onNotice(`Updated niche "${payload.name}".`);
      } else {
        await apiClient.createNiche(payload);
        onNotice(`Created niche "${payload.name}".`);
      }
      setFormOpen(false);
      await onReload();
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setSaving(false);
    }
  }

  async function handleDeleteNiche(niche: Niche) {
    try {
      await apiClient.deleteNiche(niche.id);
      await onReload();
      onNotice(`Deleted niche "${niche.name}".`);
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleShareNiche(nicheId: string, e: FormEvent) {
    e.preventDefault();
    const email = (shareEmails[nicheId] ?? "").trim();
    if (!email) return;
    setSharingNicheId(nicheId);
    try {
      await apiClient.shareNiche(nicheId, { email });
      setShareEmails((prev) => ({ ...prev, [nicheId]: "" }));
      await onReload();
      onNotice(`Invitation sent to ${email}.`);
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setSharingNicheId(null);
    }
  }

  async function handleRemoveShare(nicheId: string, shareId: string) {
    try {
      await apiClient.removeNicheShare(nicheId, shareId);
      await onReload();
      onNotice("Removed user from niche.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  async function handleRespondInvite(shareId: string, action: "accept" | "decline") {
    try {
      await apiClient.respondNicheInvite(shareId, action);
      await onReload();
      onNotice(action === "accept" ? "Niche invite accepted." : "Niche invite declined.");
    } catch (err) {
      onNotice((err as Error).message);
    }
  }

  const allTagOptions = Array.from(
    new Set([...availableTags.map((t) => t.tag), ...selectedTags]),
  ).sort((a, b) => a.localeCompare(b));

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-lg font-semibold tracking-tight">Niches</h2>
          <p className="text-xs text-muted-foreground">
            Group feeds dynamically by individual feed, category, or tag and share them via invite.
          </p>
        </div>
        <Button size="sm" onClick={openCreateDialog}>
          <Plus className="size-4" />
          New Niche
        </Button>
      </div>

      {/* Pending Invites */}
      {nichesData.pending_invites.length > 0 && (
        <Card className="border-primary/40">
          <CardHeader className="pb-3">
            <div className="flex items-center justify-between">
              <div>
                <CardTitle className="flex items-center gap-2 text-base">
                  <UserPlus className="size-4 text-primary" />
                  Pending Niche Invites
                </CardTitle>
                <CardDescription className="text-xs">
                  Accept an invite to view its feeds in your Reader and Feeds tabs, or decline it.
                </CardDescription>
              </div>
              <Badge>{nichesData.pending_invites.length} pending</Badge>
            </div>
          </CardHeader>
          <Separator />
          <CardContent className="divide-y pt-2">
            {nichesData.pending_invites.map((invite) => (
              <div
                key={invite.share_id}
                className="flex flex-col gap-3 py-3 sm:flex-row sm:items-center sm:justify-between"
              >
                <div className="min-w-0 space-y-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <p className="text-sm font-medium">{invite.niche_name}</p>
                    <Badge variant="secondary">{invite.feed_count} feeds</Badge>
                  </div>
                  {invite.niche_description && (
                    <p className="text-xs text-muted-foreground">{invite.niche_description}</p>
                  )}
                  <p className="text-[11px] text-muted-foreground">
                    Invited by{" "}
                    <span className="font-medium text-foreground">
                      {invite.owner_display_name ?? invite.owner_email ?? "User"}
                    </span>
                    {invite.owner_email && invite.owner_display_name
                      ? ` (${invite.owner_email})`
                      : ""}
                  </p>
                </div>
                <div className="flex shrink-0 items-center gap-2">
                  <Button
                    size="sm"
                    onClick={() => handleRespondInvite(invite.share_id, "accept")}
                  >
                    <Check className="size-3.5" />
                    Accept
                  </Button>
                  <Button
                    size="sm"
                    variant="outline"
                    onClick={() => handleRespondInvite(invite.share_id, "decline")}
                  >
                    <X className="size-3.5" />
                    Decline
                  </Button>
                </div>
              </div>
            ))}
          </CardContent>
        </Card>
      )}

      {/* My Niches */}
      <Card>
        <CardHeader className="flex flex-row items-center justify-between space-y-0">
          <div>
            <CardTitle className="text-base">My Niches</CardTitle>
            <CardDescription className="text-xs">
              Only you can edit rules or manage who is invited to your niches.
            </CardDescription>
          </div>
          <Badge variant="secondary">{nichesData.owned.length}</Badge>
        </CardHeader>
        <Separator />
        <CardContent className="space-y-4 pt-4">
          {nichesData.owned.length === 0 ? (
            <div className="flex flex-col items-center justify-center py-10 text-center text-muted-foreground">
              <Layers className="mb-3 size-7" />
              <p className="text-sm font-medium text-foreground">No niches created yet</p>
              <p className="mt-1 text-xs">
                Combine feeds, categories, and tags into a dynamic niche you can read or share.
              </p>
            </div>
          ) : (
            nichesData.owned.map((niche) => (
              <div key={niche.id} className="space-y-3 rounded-lg border p-4">
                <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                  <div className="min-w-0 space-y-1">
                    <div className="flex flex-wrap items-center gap-2">
                      <h3 className="text-sm font-semibold">{niche.name}</h3>
                      <Badge variant="secondary">{niche.resolved_feeds.length} feeds</Badge>
                      {niche.categories?.map((cat) => (
                        <Badge key={`cat-${cat}`} variant="outline" className="text-[11px]">
                          cat:{cat}
                        </Badge>
                      ))}
                      {niche.tags?.map((tag) => (
                        <Badge key={`tag-${tag}`} variant="outline" className="text-[11px]">
                          #{tag}
                        </Badge>
                      ))}
                    </div>
                    {niche.description && (
                      <p className="text-xs text-muted-foreground">{niche.description}</p>
                    )}
                  </div>
                  <div className="flex shrink-0 items-center gap-1.5">
                    <Button
                      size="sm"
                      variant="secondary"
                      onClick={() => onOpenInReader(niche.id)}
                    >
                      <BookOpen className="size-3.5" />
                      Open in Reader
                    </Button>
                    <Button
                      size="icon"
                      variant="ghost"
                      onClick={() => openEditDialog(niche)}
                      title="Edit niche"
                    >
                      <Edit3 className="size-4" />
                    </Button>
                    <Button
                      size="icon"
                      variant="ghost"
                      onClick={() => handleDeleteNiche(niche)}
                      title="Delete niche"
                    >
                      <Trash2 className="size-4 text-muted-foreground hover:text-destructive" />
                    </Button>
                  </div>
                </div>

                {niche.resolved_feeds.length > 0 && (
                  <div className="flex flex-wrap gap-1.5">
                    {niche.resolved_feeds.map((feed) => (
                      <Badge key={feed.id} variant="secondary" className="text-[11px] font-normal">
                        {feed.title ?? feed.url}
                      </Badge>
                    ))}
                  </div>
                )}

                <Separator />

                {/* Share Management */}
                <div className="space-y-2">
                  <div className="flex items-center gap-1.5 text-xs font-medium text-muted-foreground">
                    <Share2 className="size-3.5" />
                    <span>Shared Users ({niche.shares.length})</span>
                  </div>
                  <form
                    onSubmit={(e) => handleShareNiche(niche.id, e)}
                    className="flex flex-wrap items-center gap-2"
                  >
                    <Input
                      type="email"
                      value={shareEmails[niche.id] ?? ""}
                      onChange={(e) =>
                        setShareEmails((prev) => ({ ...prev, [niche.id]: e.target.value }))
                      }
                      placeholder="Invite user by email..."
                      className="h-8 max-w-xs text-xs"
                    />
                    <Button
                      type="submit"
                      size="sm"
                      variant="outline"
                      disabled={sharingNicheId === niche.id}
                    >
                      <UserPlus className="size-3.5" />
                      Share
                    </Button>
                  </form>
                  {niche.shares.length > 0 && (
                    <div className="flex flex-wrap gap-2 pt-1">
                      {niche.shares.map((share) => (
                        <div
                          key={share.id}
                          className="flex items-center gap-1.5 rounded-md border bg-muted/40 px-2 py-1 text-xs"
                        >
                          <span>
                            {share.shared_with_display_name ??
                              share.shared_with_email ??
                              share.shared_with_user_id}
                          </span>
                          <Badge
                            variant={
                              share.status === "accepted"
                                ? "default"
                                : share.status === "declined"
                                  ? "destructive"
                                  : "secondary"
                            }
                            className="px-1.5 py-0 text-[10px]"
                          >
                            {share.status}
                          </Badge>
                          <button
                            type="button"
                            onClick={() => handleRemoveShare(niche.id, share.id)}
                            className="ml-0.5 text-muted-foreground hover:text-destructive cursor-pointer"
                            title="Remove user from niche"
                          >
                            <X className="size-3" />
                          </button>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              </div>
            ))
          )}
        </CardContent>
      </Card>

      {/* Shared With Me */}
      <Card>
        <CardHeader className="flex flex-row items-center justify-between space-y-0">
          <div>
            <CardTitle className="flex items-center gap-2 text-base">
              <Users className="size-4" />
              Shared With Me
            </CardTitle>
            <CardDescription className="text-xs">
              Read-only niches shared by other users. You can view their feeds or leave anytime.
            </CardDescription>
          </div>
          <Badge variant="secondary">{nichesData.shared_with_me.length}</Badge>
        </CardHeader>
        <Separator />
        <CardContent className="space-y-3 pt-4">
          {nichesData.shared_with_me.length === 0 ? (
            <p className="py-6 text-center text-xs text-muted-foreground">
              No accepted shared niches yet.
            </p>
          ) : (
            nichesData.shared_with_me.map((niche) => (
              <div
                key={niche.id}
                className="flex flex-col gap-3 rounded-lg border p-4 sm:flex-row sm:items-start sm:justify-between"
              >
                <div className="min-w-0 space-y-1.5">
                  <div className="flex flex-wrap items-center gap-2">
                    <h3 className="text-sm font-semibold">{niche.name}</h3>
                    <Badge variant="outline" className="text-[11px]">
                      Owner: {niche.owner_display_name ?? niche.owner_email ?? "User"}
                    </Badge>
                    <Badge variant="secondary">{niche.resolved_feeds.length} feeds</Badge>
                  </div>
                  {niche.description && (
                    <p className="text-xs text-muted-foreground">{niche.description}</p>
                  )}
                  {niche.resolved_feeds.length > 0 && (
                    <div className="flex flex-wrap gap-1.5 pt-1">
                      {niche.resolved_feeds.map((feed) => (
                        <Badge
                          key={feed.id}
                          variant="secondary"
                          className="text-[11px] font-normal"
                        >
                          {feed.title ?? feed.url}
                        </Badge>
                      ))}
                    </div>
                  )}
                </div>
                <div className="flex shrink-0 items-center gap-2">
                  <Button size="sm" variant="secondary" onClick={() => onOpenInReader(niche.id)}>
                    <BookOpen className="size-3.5" />
                    Open in Reader
                  </Button>
                  {niche.share_id && (
                    <Button
                      size="sm"
                      variant="outline"
                      onClick={() => handleRespondInvite(niche.share_id!, "decline")}
                    >
                      Leave
                    </Button>
                  )}
                </div>
              </div>
            ))
          )}
        </CardContent>
      </Card>

      {/* Create / Edit Modal */}
      <Dialog open={formOpen} onOpenChange={setFormOpen}>
        <DialogContent className="max-h-[85vh] overflow-y-auto sm:max-w-lg">
          <DialogHeader>
            <DialogTitle>{editingNiche ? "Edit Niche" : "Create Niche"}</DialogTitle>
            <DialogDescription>
              Select individual feeds, categories, and/or tags. Feeds matching selected categories
              or tags are included automatically.
            </DialogDescription>
          </DialogHeader>
          <form onSubmit={handleSaveNiche} className="space-y-4">
            <div className="space-y-1.5">
              <Label htmlFor="niche-name">Name</Label>
              <Input
                id="niche-name"
                value={name}
                onChange={(e) => setName(e.target.value)}
                placeholder="e.g. Security & Systems"
                required
              />
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="niche-desc">Description (optional)</Label>
              <Textarea
                id="niche-desc"
                value={description}
                onChange={(e) => setDescription(e.target.value)}
                placeholder="What this niche tracks..."
                rows={2}
              />
            </div>

            {availableCategories.length > 0 && (
              <div className="space-y-1.5">
                <Label>Categories (auto-includes new feeds in category)</Label>
                <div className="flex flex-wrap gap-1.5">
                  {availableCategories.map((cat) => {
                    const active = selectedCategories.includes(cat);
                    return (
                      <Button
                        key={cat}
                        type="button"
                        size="sm"
                        variant={active ? "default" : "outline"}
                        className="h-7 px-2.5 text-xs"
                        onClick={() =>
                          toggleItem(selectedCategories, cat, setSelectedCategories)
                        }
                      >
                        {cat}
                      </Button>
                    );
                  })}
                </div>
              </div>
            )}

            <div className="space-y-1.5">
              <Label>Tags (auto-includes feeds with matching tagged articles)</Label>
              <div className="flex gap-2">
                <Input
                  value={customTagInput}
                  onChange={(e) => setCustomTagInput(e.target.value)}
                  placeholder="Add tag (e.g. rust)"
                  className="h-8 text-xs"
                  onKeyDown={(e) => {
                    if (e.key === "Enter") {
                      e.preventDefault();
                      handleAddCustomTag();
                    }
                  }}
                />
                <Button type="button" size="sm" variant="outline" onClick={handleAddCustomTag}>
                  Add
                </Button>
              </div>
              {allTagOptions.length > 0 && (
                <div className="flex max-h-28 flex-wrap gap-1.5 overflow-y-auto pt-1">
                  {allTagOptions.map((tag) => {
                    const active = selectedTags.includes(tag);
                    return (
                      <Button
                        key={tag}
                        type="button"
                        size="sm"
                        variant={active ? "default" : "outline"}
                        className="h-6 px-2 text-[11px]"
                        onClick={() => toggleItem(selectedTags, tag, setSelectedTags)}
                      >
                        #{tag}
                      </Button>
                    );
                  })}
                </div>
              )}
            </div>

            {subscriptions.length > 0 && (
              <div className="space-y-1.5">
                <Label>Individual Feeds</Label>
                <div className="max-h-40 space-y-1 overflow-y-auto rounded-md border p-2">
                  {subscriptions.map((sub) => {
                    const active = selectedFeedIds.includes(sub.feed_id);
                    const label = sub.custom_title ?? sub.feed.title ?? sub.feed.url;
                    return (
                      <label
                        key={sub.id}
                        className="flex items-center gap-2 rounded px-1.5 py-1 text-xs hover:bg-muted/60 cursor-pointer"
                      >
                        <input
                          type="checkbox"
                          checked={active}
                          onChange={() =>
                            toggleItem(selectedFeedIds, sub.feed_id, setSelectedFeedIds)
                          }
                        />
                        <span className="truncate">{label}</span>
                        {sub.category && (
                          <Badge variant="outline" className="ml-auto text-[10px]">
                            {sub.category}
                          </Badge>
                        )}
                      </label>
                    );
                  })}
                </div>
              </div>
            )}

            <DialogFooter>
              <Button type="button" variant="outline" onClick={() => setFormOpen(false)}>
                Cancel
              </Button>
              <Button type="submit" disabled={saving}>
                {saving ? "Saving..." : editingNiche ? "Save Changes" : "Create Niche"}
              </Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>
    </div>
  );
}
