import { Check, ChevronsUpDown, X } from "lucide-react";
import { useMemo, useState } from "react";

import { type Subscription } from "@/api";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Command,
  CommandEmpty,
  CommandGroup,
  CommandInput,
  CommandItem,
  CommandList,
} from "@/components/ui/command";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { ScrollArea } from "@/components/ui/scroll-area";
import { cn } from "@/lib/utils";

interface FeedComboboxProps {
  subscriptions: Subscription[];
  selectedFeedIds: string[];
  onChange: (next: string[]) => void;
  placeholder?: string;
  emptyLabel?: string;
  className?: string;
}

export function FeedCombobox({
  subscriptions,
  selectedFeedIds,
  onChange,
  placeholder = "Select feeds...",
  emptyLabel = "No matching feeds.",
  className,
}: FeedComboboxProps) {
  const [open, setOpen] = useState(false);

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
    <div className={cn("min-w-0 space-y-2", className)}>
      <Popover open={open} onOpenChange={setOpen}>
        <PopoverTrigger asChild>
          <Button
            type="button"
            variant="outline"
            role="combobox"
            aria-expanded={open}
            className="h-9 w-full justify-between px-3 text-left text-xs font-normal"
          >
            <span className="truncate">
              {selectedFeedIds.length === 0
                ? placeholder
                : `${selectedFeedIds.length} feed${selectedFeedIds.length === 1 ? "" : "s"} selected`}
            </span>
            <ChevronsUpDown className="ml-2 size-3.5 shrink-0 opacity-60" />
          </Button>
        </PopoverTrigger>
        <PopoverContent
          align="start"
          collisionPadding={12}
          className="w-auto min-w-[max(var(--radix-popover-trigger-width),300px)] max-w-[min(28rem,calc(100vw-2rem))] p-0"
        >
          <Command>
            <div className="flex items-center">
              <div className="min-w-0 flex-1">
                <CommandInput
                  placeholder="Search feeds by name, URL, or category..."
                  className="h-8 text-xs"
                />
              </div>
              {selectedFeedIds.length > 0 && (
                <button
                  type="button"
                  onClick={() => onChange([])}
                  className="mr-2 shrink-0 text-[11px] text-primary hover:underline cursor-pointer"
                >
                  Clear
                </button>
              )}
            </div>
            <CommandList className="max-h-none overflow-hidden">
              <ScrollArea className="max-h-60">
                <CommandEmpty>{emptyLabel}</CommandEmpty>
                <CommandGroup className="pr-2.5">
                  {subscriptions.map((sub) => {
                    const selected = selectedFeedIds.includes(sub.feed_id);
                    const label = sub.custom_title ?? sub.feed.title ?? sub.feed.url;
                    return (
                      <CommandItem
                        key={sub.id}
                        value={sub.feed_id}
                        keywords={[label, sub.feed.url, sub.category ?? ""]}
                        onSelect={() => toggleFeed(sub.feed_id)}
                        className="items-start gap-2 text-xs"
                      >
                        <Check
                          className={cn(
                            "mt-0.5 size-3.5 shrink-0",
                            selected ? "opacity-100" : "opacity-0",
                          )}
                        />
                        <span
                          className="min-w-0 flex-1 whitespace-normal break-words leading-snug"
                          title={label}
                        >
                          {label}
                        </span>
                        {sub.category && (
                          <Badge variant="outline" className="mt-0.5 shrink-0 text-[10px]">
                            {sub.category}
                          </Badge>
                        )}
                      </CommandItem>
                    );
                  })}
                </CommandGroup>
              </ScrollArea>
            </CommandList>
          </Command>
        </PopoverContent>
      </Popover>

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
