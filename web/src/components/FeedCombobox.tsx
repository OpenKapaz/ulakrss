import { Check, ChevronsUpDown, Search, X } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";

import { type Subscription } from "@/api";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";

interface FeedComboboxProps {
  subscriptions: Subscription[];
  selectedFeedIds: string[];
  onChange: (next: string[]) => void;
  placeholder?: string;
  emptyLabel?: string;
}

export function FeedCombobox({
  subscriptions,
  selectedFeedIds,
  onChange,
  placeholder = "Select feeds...",
  emptyLabel = "No matching feeds.",
}: FeedComboboxProps) {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState("");
  const containerRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (!open) return;
    function handleOutsideClick(e: MouseEvent) {
      if (containerRef.current && !containerRef.current.contains(e.target as Node)) {
        setOpen(false);
      }
    }
    document.addEventListener("mousedown", handleOutsideClick);
    return () => document.removeEventListener("mousedown", handleOutsideClick);
  }, [open]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return subscriptions;
    return subscriptions.filter((sub) => {
      const label = (sub.custom_title ?? sub.feed.title ?? sub.feed.url).toLowerCase();
      const url = sub.feed.url.toLowerCase();
      const cat = (sub.category ?? "").toLowerCase();
      return label.includes(q) || url.includes(q) || cat.includes(q);
    });
  }, [subscriptions, query]);

  const selectedSubscriptions = useMemo(() => {
    const byId = new Map(subscriptions.map((s) => [s.feed_id, s]));
    return selectedFeedIds.map((id) => byId.get(id)).filter((s): s is Subscription => Boolean(s));
  }, [subscriptions, selectedFeedIds]);

  function toggleFeed(feedId: string) {
    if (selectedFeedIds.includes(feedId)) {
      onChange(selectedFeedIds.filter((id) => id !== feedId));
    } else {
      onChange([...selectedFeedIds, feedId]);
    }
  }

  return (
    <div ref={containerRef} className="relative min-w-0 space-y-2">
      <Button
        type="button"
        variant="outline"
        role="combobox"
        aria-expanded={open}
        onClick={() => setOpen((prev) => !prev)}
        className="h-9 w-full justify-between px-3 text-xs font-normal"
      >
        <span className="truncate">
          {selectedFeedIds.length === 0
            ? placeholder
            : `${selectedFeedIds.length} feed${selectedFeedIds.length === 1 ? "" : "s"} selected`}
        </span>
        <ChevronsUpDown className="ml-2 size-3.5 shrink-0 opacity-60" />
      </Button>

      {open && (
        <div className="w-full min-w-0 overflow-hidden rounded-md border bg-popover text-popover-foreground shadow-md">
          <div className="flex items-center gap-2 border-b px-2.5 py-1.5">
            <Search className="size-3.5 shrink-0 text-muted-foreground" />
            <Input
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Search feeds by name, URL, or category..."
              className="h-7 border-0 bg-transparent px-0 text-xs shadow-none focus-visible:ring-0"
            />
            {selectedFeedIds.length > 0 && (
              <button
                type="button"
                onClick={() => onChange([])}
                className="shrink-0 text-[11px] text-primary hover:underline cursor-pointer"
              >
                Clear
              </button>
            )}
          </div>
          <div className="max-h-48 overflow-y-auto p-1">
            {filtered.length === 0 ? (
              <p className="py-4 text-center text-xs text-muted-foreground">{emptyLabel}</p>
            ) : (
              filtered.map((sub) => {
                const selected = selectedFeedIds.includes(sub.feed_id);
                const label = sub.custom_title ?? sub.feed.title ?? sub.feed.url;
                return (
                  <button
                    key={sub.id}
                    type="button"
                    onClick={() => toggleFeed(sub.feed_id)}
                    className={cn(
                      "flex w-full min-w-0 items-center gap-2 rounded-sm px-2 py-1.5 text-left text-xs transition-colors cursor-pointer",
                      selected ? "bg-accent text-accent-foreground" : "hover:bg-accent/60",
                    )}
                  >
                    <Check
                      className={cn("size-3.5 shrink-0", selected ? "opacity-100" : "opacity-0")}
                    />
                    <span className="min-w-0 flex-1 truncate">{label}</span>
                    {sub.category && (
                      <Badge variant="outline" className="shrink-0 text-[10px]">
                        {sub.category}
                      </Badge>
                    )}
                  </button>
                );
              })
            )}
          </div>
        </div>
      )}

      {selectedSubscriptions.length > 0 && (
        <div className="flex flex-wrap gap-1.5">
          {selectedSubscriptions.map((sub) => {
            const label = sub.custom_title ?? sub.feed.title ?? sub.feed.url;
            return (
              <Badge
                key={sub.feed_id}
                variant="secondary"
                className="max-w-full gap-1 pr-1 text-[11px] font-normal"
              >
                <span className="truncate">{label}</span>
                <button
                  type="button"
                  onClick={() => toggleFeed(sub.feed_id)}
                  className="shrink-0 rounded-full p-0.5 text-muted-foreground hover:text-foreground cursor-pointer"
                  aria-label={`Remove ${label}`}
                >
                  <X className="size-3" />
                </button>
              </Badge>
            );
          })}
        </div>
      )}
    </div>
  );
}
