import { Check, ChevronsUpDown } from "lucide-react";
import { useState } from "react";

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

export interface ComboboxOption {
  value: string;
  label: string;
  description?: string;
  keywords?: string[];
  disabled?: boolean;
}

interface ComboboxProps {
  options: ComboboxOption[];
  value: string;
  onValueChange: (value: string) => void;
  placeholder?: string;
  searchPlaceholder?: string;
  emptyText?: string;
  className?: string;
  contentClassName?: string;
  disabled?: boolean;
  id?: string;
  ariaLabel?: string;
  searchable?: boolean;
}

export function Combobox({
  options,
  value,
  onValueChange,
  placeholder = "Select option...",
  searchPlaceholder = "Search...",
  emptyText = "No matching option.",
  className,
  contentClassName,
  disabled = false,
  id,
  ariaLabel,
  searchable = true,
}: ComboboxProps) {
  const [open, setOpen] = useState(false);
  const selected = options.find((opt) => opt.value === value);

  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        <Button
          id={id}
          type="button"
          variant="outline"
          role="combobox"
          aria-expanded={open}
          aria-label={ariaLabel}
          disabled={disabled}
          className={cn(
            "h-9 w-full justify-between px-3 text-left text-xs font-normal",
            !selected && "text-muted-foreground",
            className,
          )}
        >
          <span className="truncate">{selected ? selected.label : placeholder}</span>
          <ChevronsUpDown className="ml-2 size-3.5 shrink-0 opacity-60" />
        </Button>
      </PopoverTrigger>
      <PopoverContent
        align="start"
        collisionPadding={12}
        className={cn(
          "w-auto min-w-[max(var(--radix-popover-trigger-width),280px)] max-w-[min(26rem,calc(100vw-2rem))] p-0",
          contentClassName,
        )}
      >
        <Command>
          {searchable && <CommandInput placeholder={searchPlaceholder} className="h-8 text-xs" />}
          <CommandList className="max-h-none overflow-hidden">
            <ScrollArea className="max-h-60">
              <CommandEmpty>{emptyText}</CommandEmpty>
              <CommandGroup className="pr-2.5">
                {options.map((opt) => {
                  const isSelected = opt.value === value;
                  return (
                    <CommandItem
                      key={opt.value === "" ? "__empty__" : opt.value}
                      value={opt.value === "" ? "__empty__" : opt.value}
                      keywords={[opt.label, opt.description ?? "", ...(opt.keywords ?? [])]}
                      disabled={opt.disabled}
                      onSelect={() => {
                        onValueChange(opt.value);
                        setOpen(false);
                      }}
                      className="items-start gap-2 text-xs"
                    >
                      <Check
                        className={cn(
                          "mt-0.5 size-3.5 shrink-0",
                          isSelected ? "opacity-100" : "opacity-0",
                        )}
                      />
                      <div className="min-w-0 flex-1" title={opt.label}>
                        <div className="whitespace-normal break-words leading-snug">{opt.label}</div>
                        {opt.description && (
                          <div className="whitespace-normal break-words text-[11px] leading-snug text-muted-foreground">
                            {opt.description}
                          </div>
                        )}
                      </div>
                    </CommandItem>
                  );
                })}
              </CommandGroup>
            </ScrollArea>
          </CommandList>
        </Command>
      </PopoverContent>
    </Popover>
  );
}
